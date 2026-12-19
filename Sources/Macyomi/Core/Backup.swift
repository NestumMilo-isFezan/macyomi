import Foundation

/// Saves a dated zip of the library and settings in Paths.backupsFolder.
///
/// The H2 database can't be copied safely while Suwayomi writes to it, so a
/// running Suwayomi is stopped for the copy and started again afterwards.
/// FlareSolverr keeps running.
enum Backup {
    /// How many backups to keep. Older ones are deleted after each backup.
    static let keep = 10

    /// Folders in data/ that are left out: downloaded chapters, and things
    /// Suwayomi downloads or rebuilds by itself.
    static let excludedFolders = ["downloads", "cache", "logs", "bin", "webUI", "android-compat", "local"]

    private static let prefix = "Macyomi-"

    /// Makes a backup and returns its file. `onStep` reports progress text.
    static func run(onStep: @MainActor @Sendable (String) -> Void) async throws -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: Paths.dataFolder.appendingPathComponent("database.mv.db").path) else {
            throw MacyomiError.command("There's no library to back up yet.")
        }
        try fm.createDirectory(at: Paths.backupsFolder, withIntermediateDirectories: true)

        let wasRunning = await Docker.containerState(Paths.containerName) == "running"
        if wasRunning {
            await onStep("Stopping Suwayomi for the backup…")
            try await Docker.stopService(Paths.suwayomiService)
        }

        await onStep("Backing up…")
        let zipResult = await makeZip()

        var restartError: Error?
        if wasRunning {
            await onStep("Starting Suwayomi again…")
            do { try await Docker.startService(Paths.suwayomiService) } catch { restartError = error }
        }

        let file = try zipResult.get()
        prune()
        // The zip is saved, so say so even when Suwayomi didn't come back up.
        if let restartError {
            throw MacyomiError.command(
                "Backup saved, but Suwayomi didn't start again: \(restartError.localizedDescription)")
        }
        return file
    }

    /// The newest backup, if there is one.
    static var latest: (url: URL, date: Date)? {
        backups().first
    }

    // MARK: Private

    private static func makeZip() async -> Result<URL, Error> {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let name = prefix + formatter.string(from: Date()) + ".zip"
        let final = Paths.backupsFolder.appendingPathComponent(name)
        // Written under a temporary name first, so a failed zip never
        // looks like a backup.
        let partial = Paths.backupsFolder.appendingPathComponent("." + name + ".partial")
        try? FileManager.default.removeItem(at: partial)

        var arguments = ["-r", "-q", "-y", partial.path, "data", "compose.yaml", "-x", "*.DS_Store"]
        for folder in excludedFolders { arguments.append("data/\(folder)/*") }

        let result = await Shell.run("/usr/bin/zip", arguments, in: Paths.supportFolder)
        guard result.ok else {
            try? FileManager.default.removeItem(at: partial)
            let detail = result.output.split(separator: "\n").last.map(String.init) ?? ""
            return .failure(MacyomiError.command("Backup failed. \(detail)"))
        }
        do {
            try FileManager.default.moveItem(at: partial, to: final)
            return .success(final)
        } catch {
            return .failure(error)
        }
    }

    /// Backups, newest first.
    private static func backups() -> [(url: URL, date: Date)] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: Paths.backupsFolder,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return files
            .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "zip" }
            .map { url in
                let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return (url, date)
            }
            .sorted { $0.date > $1.date }
    }

    /// Deletes all but the newest `keep` backups.
    private static func prune() {
        for old in backups().dropFirst(keep) {
            try? FileManager.default.removeItem(at: old.url)
        }
    }
}
