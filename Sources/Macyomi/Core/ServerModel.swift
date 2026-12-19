import AppKit
import Observation
import ServiceManagement

enum ServerState: Equatable {
    case checking
    case dockerStopped
    case stopped
    case starting
    case running

    var title: String {
        switch self {
        case .checking: "Checking…"
        case .dockerStopped: "Docker Desktop isn't running"
        case .stopped: "Suwayomi is stopped"
        case .starting: "Suwayomi is starting…"
        case .running: "Suwayomi is running"
        }
    }
}

enum ShareTarget: Hashable {
    case wifi, away
}

enum Dot {
    case green, amber, gray

    var color: NSColor {
        switch self {
        case .green: .systemGreen
        case .amber: .systemOrange
        case .gray: .systemGray
        }
    }
}

@MainActor
@Observable
final class ServerModel {
    private(set) var state: ServerState = .checking
    /// What the app is doing right now, such as "Stopping…". Nil when idle.
    private(set) var activity: String?
    private(set) var lastError: String?
    private(set) var opensAtLogin = false
    /// Docker engine version, such as "29.10.2". Nil when Docker isn't running.
    private(set) var dockerVersion: String?
    private(set) var flareSolverrRunning = false
    /// Memory use in bytes. Nil while the container isn't running.
    private(set) var suwayomiMemory: Int64?
    private(set) var flareSolverrMemory: Int64?
    private(set) var lastUpdateCheck: Date? = Updater.lastCheck
    private(set) var lastBackup: Date? = Backup.latest?.date
    /// Wi-Fi access: Suwayomi's port is published on every network (0.0.0.0).
    private(set) var lanAccess = LANAccess.isEnabled
    /// The Mac's network address, such as "192.168.1.20". Nil without a network.
    private(set) var networkAddress: String?
    /// QR code for `lanURL`, made again only when the address changes.
    private(set) var lanQRCode: NSImage?
    /// True while Wi-Fi access is on and the macOS firewall might block phones.
    private(set) var showFirewallHint = false
    /// The "Keep Mac Awake" option. Off by default.
    private(set) var keepAwake = UserDefaults.standard.bool(forKey: ServerModel.keepAwakeKey)
    /// True while the sleep assertion is held: the option is on and Suwayomi runs.
    private(set) var isKeepingAwake = false
    @ObservationIgnored private let awake = KeepAwake()

    /// Access from Away (Cloudflare Tunnel).
    private(set) var tunnelEnabled = Tunnel.isEnabled
    private(set) var tunnelHasToken = Tunnel.hasToken
    private(set) var tunnelHostname = Tunnel.hostname
    private(set) var tunnelStatus: Tunnel.Status = .off
    /// A quick tunnel's current trycloudflare.com address, read from its log.
    private(set) var tunnelQuickURL: URL?
    /// QR code for `tunnelURL`, made again only when the address changes.
    private(set) var tunnelQRCode: NSImage?
    @ObservationIgnored private var tunnelQRCodeFor: URL?

    /// Which address the shared card shows when both Wi-Fi Access and
    /// Access from Away are on.
    var shareChoice: ShareTarget = .away

    /// True for a moment after Copy, so the button can show a checkmark.
    private(set) var justCopiedAddress = false

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    /// When the automatic update check last ran, successful or not, so a
    /// failing check (no network) waits an hour before it tries again.
    @ObservationIgnored private var lastAutoUpdateAttempt = Date.distantPast

    var dot: Dot {
        if activity != nil { return .amber }
        switch state {
        case .running: return .green
        case .starting: return .amber
        case .checking, .dockerStopped, .stopped: return .gray
        }
    }

    var statusLine: String { activity ?? state.title }
    var isBusy: Bool { activity != nil }
    var canStart: Bool { !isBusy && (state == .stopped || state == .dockerStopped) }
    var canStop: Bool { !isBusy && (state == .running || state == .starting) }
    var canRestart: Bool { !isBusy && (state == .running || state == .starting) }
    var canOpen: Bool { state == .running }
    var canUpdate: Bool { !isBusy && state != .checking }
    var canBackUp: Bool { !isBusy && state != .checking && state != .starting }
    var canChangeLANAccess: Bool { !isBusy && state != .checking }

    /// The addresses that can be shown now: Wi-Fi while it's on and has an
    /// address, Anywhere while the tunnel is connected.
    var shareTargets: [ShareTarget] {
        var targets: [ShareTarget] = []
        if lanAccess, lanURL != nil { targets.append(.wifi) }
        if tunnelStatus == .connected, tunnelURL != nil { targets.append(.away) }
        return targets
    }

    /// The address the card shows: the chosen one if it's there, else the other.
    var shownShareTarget: ShareTarget? {
        shareTargets.contains(shareChoice) ? shareChoice : shareTargets.first
    }

    var canChangeTunnel: Bool { !isBusy && state != .checking }

    /// A quick tunnel until your own domain's token is saved.
    var tunnelIsQuick: Bool { !tunnelHasToken }

    /// The address to open: the quick tunnel's current one, or
    /// "https://manga.example.com" for your own domain.
    var tunnelURL: URL? {
        tunnelIsQuick ? tunnelQuickURL : tunnelHostname.flatMap { URL(string: "https://\($0)") }
    }

    /// "192.168.1.20:4567", shown in the panel without the scheme.
    var lanHostAndPort: String? { networkAddress.map { "\($0):4567" } }

    /// "http://192.168.1.20:4567" for phones, or nil without a network address.
    var lanURL: String? { networkAddress.map { "http://\($0):4567" } }

    /// Where Suwayomi listens, for the panel: "127.0.0.1:4567" or "Wi-Fi :4567".
    var listenLabel: String { lanAccess ? "Wi-Fi :4567" : "127.0.0.1:4567" }

    /// The power switch: on while Suwayomi runs or starts.
    var isOn: Bool { state == .running || state == .starting }

    func setOn(_ on: Bool) {
        if on, canStart { start() } else if !on, canStop { stop() }
    }

    init() {
        setUpLoginItemOnFirstRun()
        Notifier.shared.setUp()
        Task { await updateFirewallHint() }
        try? Paths.installComposeFileIfNeeded()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                self.runDailyUpdateCheckIfDue()
                let fast = self.state == .starting || self.state == .checking
                try? await Task.sleep(for: .seconds(fast ? 2 : 5))
            }
        }
    }

    // MARK: Status

    func refresh() async {
        refreshNetworkAddress()
        dockerVersion = await Docker.version()
        defer { updateKeepAwake() }
        guard dockerVersion != nil else {
            state = .dockerStopped
            tunnelStatus = tunnelEnabled ? .waiting : .off
            flareSolverrRunning = false
            suwayomiMemory = nil
            flareSolverrMemory = nil
            return
        }
        flareSolverrRunning = await Docker.containerState(Paths.flareSolverrContainer) == "running"
        let suwayomiState = await Docker.containerState(Paths.containerName)
        switch suwayomiState {
        case "running":
            state = await WebCheck.isUp() ? .running : .starting
        case "restarting", "created":
            state = .starting
        default:
            state = .stopped
        }
        await refreshMemory(suwayomiRunning: suwayomiState == "running")
        await refreshTunnel()
    }

    private func refreshMemory(suwayomiRunning: Bool) async {
        var names: [String] = []
        if suwayomiRunning { names.append(Paths.containerName) }
        if flareSolverrRunning { names.append(Paths.flareSolverrContainer) }
        let use = names.isEmpty ? [:] : await Docker.memoryUse(names)
        suwayomiMemory = use[Paths.containerName]
        flareSolverrMemory = use[Paths.flareSolverrContainer]
    }

    private func refreshNetworkAddress() {
        let address = lanAccess ? LANAccess.networkAddress() : nil
        guard address != networkAddress || (address != nil && lanQRCode == nil) else { return }
        networkAddress = address
        lanQRCode = lanURL.flatMap(LANAccess.qrCode(for:))
    }

    // MARK: Access from Away

    private func refreshTunnel() async {
        // The switch is off, but a tunnel container still runs: one whose
        // removal failed, or one Docker restarted by its restart policy.
        if !tunnelEnabled, !isBusy, await Tunnel.anyContainerRunning() {
            do {
                try await Docker.removeTunnel()
            } catch {
                tunnelStatus = .failed("The tunnel is still running and couldn't be stopped: "
                                       + error.localizedDescription)
                tunnelQuickURL = nil
                return
            }
        }
        let (status, quickURL) = await Tunnel.status(suwayomiOn: isOn)
        tunnelStatus = status
        tunnelQuickURL = quickURL
        let url = status == .connected ? tunnelURL : nil
        if url != tunnelQRCodeFor {
            tunnelQRCodeFor = url
            tunnelQRCode = url.flatMap { LANAccess.qrCode(for: $0.absoluteString) }
        }
    }

    /// Turns the tunnel's profile on or off in .env. If Suwayomi runs, the
    /// tunnel container is started or removed now; otherwise it follows the
    /// next Start.
    func setTunnel(_ on: Bool) {
        guard on != tunnelEnabled else { return }
        perform(on ? "Starting the tunnel…" : "Stopping the tunnel…",
                failure: "Access from Away didn't change") {
            try Paths.installComposeFileIfNeeded()
            if on {
                try Tunnel.setEnabled(true)
                self.tunnelEnabled = true
                if self.isOn { try await Docker.upService(Tunnel.mode.service) }
            } else {
                // Remove the container before the switch says Off, so a
                // failed removal never leaves Suwayomi public behind an Off
                // switch. With Docker stopped there's nothing to remove now;
                // refreshTunnel removes a leftover container once Docker runs.
                if await Docker.isRunning() { try await Docker.removeTunnel() }
                try Tunnel.setEnabled(false)
                self.tunnelEnabled = false
            }
        }
    }

    /// Asks for the public hostname and the token from the Cloudflare dashboard.
    func setUpTunnel() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Use My Own Domain"
        alert.informativeText = "Paste them from your tunnel in the Cloudflare dashboard."
        let host = NSTextField(frame: NSRect(x: 0, y: 30, width: 320, height: 24))
        host.placeholderString = "manga.example.com"
        host.stringValue = tunnelHostname ?? ""
        let token = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        token.placeholderString = tunnelHasToken ? "Token (leave empty to keep the saved one)" : "Install command or token"
        let fields = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 54))
        fields.addSubview(host)
        fields.addSubview(token)
        alert.accessoryView = fields
        alert.window.initialFirstResponder = host
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        guard let hostname = Tunnel.cleanHostname(host.stringValue) else {
            lastError = "Access from Away: enter a hostname such as manga.example.com."
            return
        }
        let pasted = token.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if !pasted.isEmpty {
                guard let value = Tunnel.extractToken(from: pasted) else {
                    lastError = "Access from Away: that doesn't contain a tunnel token (it starts with eyJ)."
                    return
                }
                try Tunnel.saveToken(value)
            } else if !Tunnel.hasToken {
                lastError = "Access from Away: paste the install command or token."
                return
            }
            Tunnel.hostname = hostname
            tunnelHostname = hostname
            tunnelHasToken = Tunnel.hasToken
            lastError = nil
            // A new token (or the move from a quick tunnel) needs a new container.
            if tunnelEnabled, !pasted.isEmpty {
                switchTunnelContainer("Restarting the tunnel…")
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Deletes the saved token and hostname, so the tunnel goes back to a
    /// quick tunnel. A tunnel that's on stays on, at a temporary address.
    func removeTunnel() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Stop Using Your Own Domain?"
        alert.informativeText = "Deletes its token from this Mac. Access from Away goes back to a temporary address."
        alert.addButton(withTitle: "Stop Using")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try Tunnel.removeToken()
        } catch {
            lastError = error.localizedDescription
            return
        }
        tunnelHasToken = false
        tunnelHostname = nil
        switchTunnelContainer("Switching to a temporary address…")
    }

    /// After the mode changed: removes the old tunnel container, points .env
    /// at the new mode's profile and, if Suwayomi runs, starts the new one.
    private func switchTunnelContainer(_ label: String) {
        // Point .env at the new mode now, even if another action is running
        // and the container switch below is skipped: the next Start then
        // uses the right tunnel.
        if tunnelEnabled { try? Tunnel.setEnabled(true) }
        perform(label, failure: "The tunnel didn't restart") {
            try await Docker.removeTunnel()
            guard self.tunnelEnabled else { return }
            try Tunnel.setEnabled(true)
            if self.isOn { try await Docker.upService(Tunnel.mode.service) }
        }
    }

    func openTunnelURL() {
        if let tunnelURL { NSWorkspace.shared.open(tunnelURL) }
    }

    func copyTunnelURL() {
        guard let tunnelURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(tunnelURL.absoluteString, forType: .string)
        flashCopied()
    }

    // MARK: Keep awake

    private static let keepAwakeKey = "keepAwake"

    func setKeepAwake(_ on: Bool) {
        keepAwake = on
        UserDefaults.standard.set(on, forKey: Self.keepAwakeKey)
        updateKeepAwake()
    }

    /// Holds the assertion only while the option is on and Suwayomi runs or starts.
    private func updateKeepAwake() {
        awake.hold(keepAwake && isOn)
        isKeepingAwake = awake.isHolding
    }

    // MARK: Wi-Fi access

    private static let firewallHintDismissedKey = "firewallHintDismissed"

    /// Writes the bind address to .env. If Suwayomi runs, only its container
    /// is recreated with the new port; a stopped Suwayomi uses it at the next Start.
    func setLANAccess(_ on: Bool) {
        guard on != lanAccess else { return }
        perform(on ? "Turning on Wi-Fi access…" : "Turning off Wi-Fi access…",
                failure: "Wi-Fi access didn't change") {
            try Paths.installComposeFileIfNeeded()
            try LANAccess.setEnabled(on)
            if self.isOn {
                do {
                    try await Docker.upService(Paths.suwayomiService)
                } catch {
                    try? LANAccess.setEnabled(!on)
                    throw error
                }
            }
            self.lanAccess = on
            self.refreshNetworkAddress()
            await self.updateFirewallHint()
        }
    }

    private func updateFirewallHint() async {
        let dismissed = UserDefaults.standard.bool(forKey: Self.firewallHintDismissedKey)
        guard lanAccess, !dismissed else { showFirewallHint = false; return }
        showFirewallHint = await LANAccess.firewallEnabled()
    }

    func dismissFirewallHint() {
        UserDefaults.standard.set(true, forKey: Self.firewallHintDismissedKey)
        showFirewallHint = false
    }

    func copyLANURL() {
        guard let lanURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lanURL, forType: .string)
        flashCopied()
    }

    /// Shows a checkmark on the copy button for a moment.
    private func flashCopied() {
        justCopiedAddress = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            justCopiedAddress = false
        }
    }

    /// Opens System Settings at Network › Firewall.
    func openFirewallSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Actions

    func start() {
        perform("Starting…", failure: "Suwayomi didn't start") {
            if !(await Docker.isRunning()) {
                self.activity = "Starting Docker Desktop…"
                try await Docker.ensureRunning()
                self.activity = "Starting…"
            }
            try Paths.installComposeFileIfNeeded()
            // Point .env at the profile for the current mode, so a missing
            // token means a quick tunnel (Docker would otherwise make an empty
            // folder in place of the token file).
            if Tunnel.isEnabled { try Tunnel.setEnabled(true) }
            try await Docker.up()
        }
    }

    func stop() {
        perform("Stopping…", failure: "Suwayomi didn't stop") { try await Docker.stop() }
    }

    func restart() {
        perform("Restarting…", failure: "Suwayomi didn't restart") { try await Docker.restart() }
    }

    // MARK: Updates

    /// The button: starts Docker Desktop if needed, pulls, and reports the
    /// result even when nothing changed.
    func checkForUpdates() {
        perform("Checking for updates…", failure: "Update failed") {
            if !(await Docker.isRunning()) {
                self.activity = "Starting Docker Desktop…"
                try await Docker.ensureRunning()
                self.activity = "Checking for updates…"
            }
            try Paths.installComposeFileIfNeeded()
            let outcome = try await Updater.run()
            self.lastUpdateCheck = Updater.lastCheck
            self.report(outcome, quietWhenUpToDate: false)
        }
    }

    /// Once a day, only while Docker Desktop already runs and the app is idle.
    /// It stays quiet when nothing is new.
    private func runDailyUpdateCheckIfDue() {
        guard Updater.isDailyCheckDue, !isBusy, dockerVersion != nil,
              state == .running || state == .stopped,
              Date().timeIntervalSince(lastAutoUpdateAttempt) > 60 * 60
        else { return }
        lastAutoUpdateAttempt = Date()
        perform("Checking for updates…", failure: "Automatic update failed") {
            try Paths.installComposeFileIfNeeded()
            let outcome = try await Updater.run()
            self.lastUpdateCheck = Updater.lastCheck
            self.report(outcome, quietWhenUpToDate: true)
        }
    }

    private func report(_ outcome: Updater.Outcome, quietWhenUpToDate: Bool) {
        switch outcome {
        case .upToDate:
            if !quietWhenUpToDate {
                Notifier.shared.post("Macyomi is up to date", "Suwayomi and FlareSolverr have no new versions.")
            }
        case .updated(let images, let applied):
            let list = images.joined(separator: " and ")
            let body = applied
                ? "Updated \(list) and restarted it."
                : "Downloaded new \(list). It's used the next time Suwayomi starts."
            Notifier.shared.post("Update installed", body)
        }
    }

    // MARK: Backups

    func backUpNow() {
        perform("Backing up…", failure: "Backup failed") {
            let file = try await Backup.run { step in self.activity = step }
            self.lastBackup = Backup.latest?.date
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize).map {
                ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file)
            }
            Notifier.shared.post(
                "Backup saved",
                [file.lastPathComponent, size].compactMap { $0 }.joined(separator: " · ")
            )
        }
    }

    func showBackups() {
        try? FileManager.default.createDirectory(at: Paths.backupsFolder, withIntermediateDirectories: true)
        if let latest = Backup.latest {
            NSWorkspace.shared.activateFileViewerSelecting([latest.url])
        } else {
            NSWorkspace.shared.open(Paths.backupsFolder)
        }
    }

    func openWebUI() {
        NSWorkspace.shared.open(Paths.webURL)
    }

    /// Opens Suwayomi's log in the default app for .log files (Console).
    /// Returns false when there's no log yet.
    @discardableResult
    func openLog() -> Bool {
        let log = Paths.dataFolder.appendingPathComponent("logs/application.log")
        guard FileManager.default.fileExists(atPath: log.path) else {
            lastError = "No log yet: Suwayomi hasn't run."
            return false
        }
        NSWorkspace.shared.open(log)
        return true
    }

    func showDataInFinder() {
        try? FileManager.default.createDirectory(at: Paths.dataFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([Paths.dataFolder])
    }

    /// Runs one action at a time. A failure shows in the panel and as a
    /// notification titled `failure`.
    private func perform(
        _ label: String, failure: String, _ work: @escaping @MainActor () async throws -> Void
    ) {
        guard !isBusy else { return }
        activity = label
        lastError = nil
        Task {
            do {
                try await work()
            } catch {
                lastError = error.localizedDescription
                Notifier.shared.post(failure, error.localizedDescription, failure: true)
            }
            await refresh()
            activity = nil
        }
    }

    // MARK: Open at login

    private static let loginItemSetUpKey = "loginItemSetUp"

    /// Turns on "Open at Login" the first time the app runs. After that the
    /// user's choice in the menu is kept.
    private func setUpLoginItemOnFirstRun() {
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: Self.loginItemSetUpKey) {
            try? SMAppService.mainApp.register()
            defaults.set(true, forKey: Self.loginItemSetUpKey)
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            lastError = nil
        } catch {
            lastError = "Open at Login: \(error.localizedDescription)"
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
