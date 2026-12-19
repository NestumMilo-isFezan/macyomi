import Foundation

enum Paths {
    static let projectName = "macyomi"
    static let containerName = "macyomi-suwayomi"
    static let flareSolverrContainer = "macyomi-flaresolverr"
    static let webURL = URL(string: "http://127.0.0.1:4567")!

    /// ~/Library/Application Support/Macyomi
    static let supportFolder: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Macyomi", isDirectory: true)

    static let composeFile = supportFolder.appendingPathComponent("compose.yaml")
    static let dataFolder = supportFolder.appendingPathComponent("data", isDirectory: true)
    /// Macyomi's own backups. Kept outside data/, which has Suwayomi's own backups/ folder.
    static let backupsFolder = supportFolder.appendingPathComponent("backups", isDirectory: true)
    /// The Compose service name of Suwayomi (the container is `containerName`).
    static let suwayomiService = "suwayomi"

    /// Compose reads this file from the project folder (next to compose.yaml).
    /// It holds MACYOMI_BIND, the address Suwayomi's port is published on.
    static let envFile = supportFolder.appendingPathComponent(".env")
    /// The tunnel service (Phase 4). The app replaces it on each launch.
    static let tunnelComposeFile = supportFolder.appendingPathComponent("compose.tunnel.yaml")
    /// The Cloudflare Tunnel token, mode 600. Not in data/, so not in backups.
    static let tunnelTokenFile = supportFolder.appendingPathComponent("tunnel-token")

    /// Writes the bundled compose.yaml to Application Support if it isn't there yet.
    /// An existing file is never replaced; only the old fixed port line is migrated.
    static func installComposeFileIfNeeded() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dataFolder, withIntermediateDirectories: true)
        try installTunnelComposeFile()
        guard !fm.fileExists(atPath: composeFile.path) else {
            try migrateComposeFile()
            return
        }
        guard let bundled = Bundle.main.url(forResource: "compose", withExtension: "yaml") else {
            throw MacyomiError.missingComposeFile
        }
        try fm.copyItem(at: bundled, to: composeFile)
    }

    /// compose.tunnel.yaml belongs to the app, so it's always replaced with
    /// the bundled copy (only when it differs).
    private static func installTunnelComposeFile() throws {
        guard let bundled = Bundle.main.url(forResource: "compose.tunnel", withExtension: "yaml") else {
            throw MacyomiError.missingComposeFile
        }
        let new = try Data(contentsOf: bundled)
        if (try? Data(contentsOf: tunnelComposeFile)) != new {
            try new.write(to: tunnelComposeFile, options: .atomic)
        }
    }

    /// Versions before 0.4.0 published the port on a fixed 127.0.0.1. This
    /// changes that one line so the Wi-Fi switch can set the address.
    private static func migrateComposeFile() throws {
        let text = try String(contentsOf: composeFile, encoding: .utf8)
        let old = "\"127.0.0.1:4567:4567\""
        guard text.contains(old) else { return }
        let new = "\"${MACYOMI_BIND:-127.0.0.1}:4567:4567\""
        try text.replacingOccurrences(of: old, with: new)
            .write(to: composeFile, atomically: true, encoding: .utf8)
    }
}

enum MacyomiError: LocalizedError {
    case missingComposeFile
    case dockerDidNotStart
    case command(String)

    var errorDescription: String? {
        switch self {
        case .missingComposeFile: "compose.yaml is missing from the app."
        case .dockerDidNotStart: "Docker Desktop didn't start in time."
        case .command(let output): output.isEmpty ? "A Docker command failed." : output
        }
    }
}
