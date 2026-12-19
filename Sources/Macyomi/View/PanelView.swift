import SwiftUI

/// The panel's content. No @State anywhere: the Command Line Tools have no
/// SwiftUI macro plugin. All state lives in the @Observable ServerModel.
struct PanelView: View {
    let model: ServerModel
    /// Closes the panel.
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            separator
            services
            if let error = model.lastError {
                errorRow(error)
            }
            separator
            accessSection
            separator
            toggles
            separator
            maintenance
            separator
            tiles
            separator
            footer
        }
        .frame(width: 320)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 26))
                .foregroundStyle(.primary)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("Macyomi")
                    .font(.system(size: 15, weight: .bold))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.isBusy {
                ProgressView().controlSize(.small)
            }
            Toggle("Suwayomi", isOn: Binding(
                get: { model.isOn },
                set: { model.setOn($0) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .disabled(model.isBusy || model.state == .checking)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var subtitle: String {
        if let activity = model.activity { return activity }
        switch model.state {
        case .checking: return "Checking…"
        case .dockerStopped: return "Docker Desktop isn't running"
        case .stopped: return "Stopped"
        case .starting: return "Starting…"
        case .running: return "Running · " + model.listenLabel
        }
    }

    // MARK: Services

    private var services: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("Services")
            serviceRow(
                "Suwayomi",
                dot: model.dot,
                detail: suwayomiDetail
            )
            serviceRow(
                "FlareSolverr",
                dot: model.flareSolverrRunning ? .green : .gray,
                detail: model.flareSolverrRunning
                    ? withMemory(model.flareSolverrMemory, "internal :8191") : "stopped"
            )
            if model.tunnelEnabled {
                serviceRow("Cloudflare Tunnel", dot: tunnelDot, detail: tunnelServiceDetail)
            }
            serviceRow(
                "Docker Desktop",
                dot: model.dockerVersion == nil ? .gray : .green,
                detail: model.dockerVersion.map { "engine \($0)" } ?? "not running"
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var suwayomiDetail: String {
        switch model.state {
        case .running: withMemory(model.suwayomiMemory, model.listenLabel)
        case .starting: withMemory(model.suwayomiMemory, "starting")
        case .checking: "checking"
        case .stopped, .dockerStopped: "stopped"
        }
    }

    /// "614 MB · 127.0.0.1:4567", or just the detail while the RAM use is unknown.
    private func withMemory(_ bytes: Int64?, _ detail: String) -> String {
        guard let bytes else { return detail }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory) + " · " + detail
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, 1)
    }

    private func serviceRow(_ name: String, dot: Dot, detail: String) -> some View {
        HStack(spacing: 9) {
            Circle()
                .fill(Color(nsColor: dot.color))
                .frame(width: 8, height: 8)
            Text(name)
                .font(.system(size: 13))
            Spacer()
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func errorRow(_ error: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(error)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    // MARK: Wi-Fi access and Access from Away

    /// Both switches share one section and one card. The card shows one QR
    /// code; with both on, a picker chooses Wi-Fi or Anywhere.
    private var accessSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            accessRow(
                "Wi-Fi Access", systemImage: "wifi",
                detail: model.lanAccess ? "Open to this network" : "This Mac only",
                isOn: Binding(get: { model.lanAccess }, set: { model.setLANAccess($0) }),
                enabled: model.canChangeLANAccess
            ) { EmptyView() }
            accessRow(
                "Access from Away", systemImage: "globe",
                detail: awayDetail,
                isOn: Binding(get: { model.tunnelEnabled }, set: { model.setTunnel($0) }),
                enabled: model.canChangeTunnel
            ) { awayMenu }
            if case .failed(let problem) = model.tunnelStatus {
                note(problem, systemImage: "exclamationmark.triangle.fill")
            }
            if model.lanAccess && model.lanURL == nil {
                note("This Mac isn't on a network.", systemImage: "wifi.slash")
            }
            if let target = model.shownShareTarget {
                shareCard(target)
            }
            if model.showFirewallHint {
                firewallHint
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private func accessRow<Extra: View>(
        _ title: String, systemImage: String, detail: String, isOn: Binding<Bool>,
        enabled: Bool, @ViewBuilder extra: () -> Extra
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 14))
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13))
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            extra()
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .disabled(!enabled)
        }
    }

    /// The optional fixed address on your own domain, out of the way.
    private var awayMenu: some View {
        Menu {
            if model.tunnelIsQuick {
                Button("Use My Own Domain…") { close(); model.setUpTunnel() }
            } else {
                Button("Change Domain…") { close(); model.setUpTunnel() }
                Button("Stop Using Own Domain…") { close(); model.removeTunnel() }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(model.isBusy)
        .help("Own domain")
    }

    private func note(_ text: String, systemImage: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: systemImage)
                .font(.system(size: 11))
                .foregroundStyle(.orange)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 30)
    }

    /// One QR code with its address, copy and open buttons.
    private func shareCard(_ target: ShareTarget) -> some View {
        let qr = target == .wifi ? model.lanQRCode : model.tunnelQRCode
        let address: String = target == .wifi
            ? (model.lanHostAndPort ?? "")
            : (model.tunnelURL.flatMap { $0.host() } ?? "")
        let hint: String = switch target {
        case .wifi: model.isOn ? "Same Wi-Fi only" : "Works once Suwayomi runs"
        case .away: model.tunnelIsQuick ? "Changes each restart" : "Cloudflare Access first"
        }
        return HStack(spacing: 12) {
            if let qr {
                Image(nsImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 68, height: 68)
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.white))
            }
            VStack(alignment: .leading, spacing: 4) {
                if model.shareTargets.count > 1 {
                    Picker("Address", selection: Binding(
                        get: { model.shownShareTarget ?? .away },
                        set: { model.shareChoice = $0 }
                    )) {
                        Text("Wi-Fi").tag(ShareTarget.wifi)
                        Text("Anywhere").tag(ShareTarget.away)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                } else {
                    Text(target == .wifi ? "ON THIS WI-FI" : "FROM ANYWHERE")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                Text(address)
                    .font(.system(size: target == .wifi ? 13 : 11, weight: .medium, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    iconButton(model.justCopiedAddress ? "checkmark" : "doc.on.doc", help: "Copy address") {
                        if target == .wifi { model.copyLANURL() } else { model.copyTunnelURL() }
                    }
                    if target == .away {
                        iconButton("arrow.up.right.square", help: "Open in browser") {
                            model.openTunnelURL(); close()
                        }
                    }
                    Text(hint)
                        .font(.system(size: 10))
                        .foregroundStyle(target == .wifi && !model.isOn ? .orange : .secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private func iconButton(_ systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .help(help)
    }

    private var firewallHint: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 12))
                .foregroundStyle(.orange)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text("The firewall may block your phone.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Button("Allow Docker in Firewall Settings…") {
                    model.openFirewallSettings(); close()
                }
                .buttonStyle(.link)
                .font(.system(size: 11))
            }
            Spacer(minLength: 0)
            Button {
                model.dismissFirewallHint()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowButtonStyle())
            .help("Don't show again")
        }
    }

    private var tunnelDot: Dot {
        switch model.tunnelStatus {
        case .connected: .green
        case .connecting: .amber
        case .failed: .amber
        case .off, .waiting: .gray
        }
    }

    private var tunnelServiceDetail: String {
        switch model.tunnelStatus {
        case .connected: "connected"
        case .connecting: "connecting"
        case .failed: "not connecting"
        case .off, .waiting: "stopped"
        }
    }

    private var awayDetail: String {
        switch model.tunnelStatus {
        case .off:
            if model.tunnelIsQuick { return "Off · temporary address" }
            return "Off · " + (model.tunnelHostname ?? "your own domain")
        case .waiting: return "Starts when Suwayomi runs"
        case .connecting: return "Connecting…"
        case .connected: return model.tunnelIsQuick ? "On · temporary address" : "On · your own domain"
        case .failed: return model.tunnelEnabled ? "Not connecting" : "Off · still running"
        }
    }

    // MARK: Toggles

    private var toggles: some View {
        VStack(spacing: 12) {
            toggleRow(
                "Keep Mac Awake",
                systemImage: model.isKeepingAwake ? "cup.and.heat.waves.fill" : "cup.and.saucer",
                detail: keepAwakeDetail,
                isOn: Binding(get: { model.keepAwake }, set: { model.setKeepAwake($0) })
            )
            toggleRow(
                "Open at Login",
                systemImage: "power",
                detail: nil,
                isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) })
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private var keepAwakeDetail: String {
        if !model.keepAwake { return "No idle sleep while Suwayomi runs" }
        return model.isKeepingAwake ? "Awake now · closing the lid sleeps" : "Starts when Suwayomi runs"
    }

    private func toggleRow(
        _ title: String, systemImage: String, detail: String?, isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 14))
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13))
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
    }

    // MARK: Maintenance

    private var maintenance: some View {
        VStack(alignment: .leading, spacing: 2) {
            actionRow(
                "Check for Updates",
                systemImage: "arrow.down.circle",
                detail: model.lastUpdateCheck.map { "checked " + relative($0) } ?? "never checked",
                enabled: model.canUpdate
            ) { model.checkForUpdates() }
            HStack(spacing: 4) {
                actionRow(
                    "Back Up Now",
                    systemImage: "archivebox",
                    detail: model.lastBackup.map { "saved " + relative($0) } ?? "none yet",
                    enabled: model.canBackUp
                ) { model.backUpNow() }
                Button {
                    model.showBackups(); close()
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 12))
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowButtonStyle())
                .help("Show backups in Finder")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func actionRow(
        _ title: String, systemImage: String, detail: String, enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 14))
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 6)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .disabled(!enabled)
    }

    /// Short enough to fit beside the row title: "just now", "20m ago", "3h ago", "2d ago".
    private func relative(_ date: Date) -> String {
        let seconds = max(0, Int(Date().timeIntervalSince(date)))
        switch seconds {
        case ..<60: return "just now"
        case ..<3_600: return "\(seconds / 60)m ago"
        case ..<86_400: return "\(seconds / 3_600)h ago"
        default: return "\(seconds / 86_400)d ago"
        }
    }

    // MARK: Tiles

    private var tiles: some View {
        HStack(spacing: 10) {
            tile("Open", systemImage: "safari", enabled: model.canOpen) {
                model.openWebUI(); close()
            }
            tile("Data", systemImage: "folder", enabled: true) {
                model.showDataInFinder(); close()
            }
            tile("Logs", systemImage: "doc.text.magnifyingglass", enabled: true) {
                if model.openLog() { close() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func tile(
        _ title: String, systemImage: String, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                // Same box for every icon, so the labels line up.
                Image(systemName: systemImage)
                    .font(.system(size: 18))
                    .frame(height: 24)
                Text(title)
                    .font(.system(size: 12))
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(TileButtonStyle())
        .disabled(!enabled)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 16) {
            Button("Restart") { model.restart() }
                .disabled(!model.canRestart)
            Spacer()
            Button("Quit Macyomi") { NSApp.terminate(nil) }
        }
        .buttonStyle(FooterButtonStyle())
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private var separator: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(height: 1)
            .padding(.horizontal, 16)
    }
}

/// Rounded tile that darkens while pressed and fades when disabled.
private struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TileBody(configuration: configuration)
    }

    private struct TileBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .foregroundStyle(.primary)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08))
                )
                .opacity(isEnabled ? 1 : 0.4)
        }
    }
}

/// Full-width row that shades while pressed and fades when disabled.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }

    private struct RowBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .foregroundStyle(.primary)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.12 : 0))
                )
                .opacity(isEnabled ? 1 : 0.4)
        }
    }
}

/// Plain text button in the secondary color, brighter while pressed.
private struct FooterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FooterBody(configuration: configuration)
    }

    private struct FooterBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 13))
                .foregroundStyle(configuration.isPressed ? .primary : .secondary)
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Rectangle())
        }
    }
}
