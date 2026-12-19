import Foundation

/// Cloudflare Tunnel for access away from home, in compose.tunnel.yaml.
/// By default it's a quick tunnel: a random trycloudflare.com address with
/// no account. Once a token for your own domain is saved, it's a named
/// tunnel with a fixed hostname. The switch turns the matching Compose
/// profile on in .env. The token is kept in a file only you can read,
/// outside the data folder and the backups.
enum Tunnel {
    enum Mode {
        case quick, ownDomain

        var profile: String { self == .quick ? "quick-tunnel" : "tunnel" }
        var service: String { self == .quick ? "cloudflared-quick" : "cloudflared" }
        var containerName: String { self == .quick ? "macyomi-cloudflared-quick" : "macyomi-cloudflared" }
    }

    static let allModes: [Mode] = [.quick, .ownDomain]
    private static let profilesKey = "COMPOSE_PROFILES"
    private static let hostnameKey = "tunnelHostname"

    enum Status: Equatable {
        case off
        /// The switch is on but Suwayomi is stopped, so the tunnel is too.
        case waiting
        case connecting
        case connected
        case failed(String)
    }

    /// A regular file only: Docker makes an empty folder in place of a
    /// missing bind-mounted file, and that folder isn't a token.
    static var hasToken: Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: Paths.tunnelTokenFile.path, isDirectory: &isFolder)
            && !isFolder.boolValue
    }

    /// Your own domain once its token is saved, otherwise a quick tunnel.
    static var mode: Mode { hasToken ? .ownDomain : .quick }

    static var isEnabled: Bool {
        let profiles = (EnvFile.value(profilesKey) ?? "").split(separator: ",")
        return allModes.contains { mode in profiles.contains { $0 == mode.profile } }
    }

    /// Turns on the profile for the current mode, or turns both off.
    static func setEnabled(_ on: Bool) throws {
        try EnvFile.set(profilesKey, on ? mode.profile : nil)
    }

    /// The public hostname set in the dashboard, such as "manga.example.com".
    static var hostname: String? {
        get { UserDefaults.standard.string(forKey: hostnameKey) }
        set { UserDefaults.standard.set(newValue, forKey: hostnameKey) }
    }

    /// Finds the token in what was pasted. The dashboard shows it inside a
    /// command (`cloudflared service install eyJ…` or `docker run … --token eyJ…`),
    /// so the longest word that starts with "eyJ" is taken.
    static func extractToken(from pasted: String) -> String? {
        pasted.split(whereSeparator: { $0.isWhitespace || $0 == "\"" || $0 == "'" })
            .map(String.init)
            .filter { $0.hasPrefix("eyJ") && $0.count > 50 }
            .max { $0.count < $1.count }
    }

    /// "https://manga.example.com/path" or "manga.example.com" → "manga.example.com".
    static func cleanHostname(_ text: String) -> String? {
        var host = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for scheme in ["https://", "http://"] where host.hasPrefix(scheme) {
            host.removeFirst(scheme.count)
        }
        host = String(host.split(separator: "/").first ?? "")
        return host.contains(".") ? host : nil
    }

    /// Saves the token so that only you can read it (mode 600).
    static func saveToken(_ token: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: Paths.supportFolder, withIntermediateDirectories: true)
        try? fm.removeItem(at: Paths.tunnelTokenFile)
        guard fm.createFile(atPath: Paths.tunnelTokenFile.path, contents: Data((token + "\n").utf8),
                            attributes: [.posixPermissions: 0o600])
        else { throw MacyomiError.command("Couldn't save the tunnel token.") }
    }

    static func removeToken() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: Paths.tunnelTokenFile.path) {
            try fm.removeItem(at: Paths.tunnelTokenFile)
        }
        hostname = nil
    }

    /// The tunnel's state from its container and log, and for a quick
    /// tunnel the address it was given.
    static func status(suwayomiOn: Bool) async -> (Status, quickURL: URL?) {
        guard isEnabled else { return (.off, nil) }
        guard suwayomiOn else { return (.waiting, nil) }
        let mode = mode
        switch await Docker.containerState(mode.containerName) {
        case "running":
            break
        case "restarting", "exited":
            return (.failed(await lastProblem(mode) ?? "The tunnel keeps stopping."), nil)
        default:
            return (.connecting, nil)
        }
        // The whole log: a quick tunnel prints its address once, at the start.
        let logs = await Shell.docker("logs", mode.containerName).output
        let url = mode == .quick ? quickURL(in: logs) : nil
        // The newest line that says something about the connection decides.
        for line in logs.split(separator: "\n").reversed() {
            if line.contains("Registered tunnel connection") {
                return (mode == .quick && url == nil ? .connecting : .connected, url)
            }
            if line.contains(" ERR ") { return (.connecting, url) }
        }
        return (.connecting, url)
    }

    /// True when either tunnel container runs or is restarting, whatever .env says.
    static func anyContainerRunning() async -> Bool {
        for mode in allModes {
            let state = await Docker.containerState(mode.containerName)
            if state == "running" || state == "restarting" { return true }
        }
        return false
    }

    /// The last https://<words>.trycloudflare.com address in the log. After a
    /// restart of the same container the newest one is the one in use.
    static func quickURL(in logs: String) -> URL? {
        let pattern = /https:\/\/[a-z0-9-]+\.trycloudflare\.com/
        return logs.matches(of: pattern).last.flatMap { URL(string: String($0.output)) }
    }

    /// The last error line of a container that keeps stopping, such as
    /// "Provided Tunnel token is not valid."
    private static func lastProblem(_ mode: Mode) async -> String? {
        let logs = await Shell.docker("logs", "--tail", "20", mode.containerName).output
        return logs.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { !$0.isEmpty && !$0.hasPrefix("See ") }
    }
}
