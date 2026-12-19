import Foundation

/// Pulls new Suwayomi and FlareSolverr images and recreates the containers
/// only when an image changed.
enum Updater {
    enum Outcome: Sendable {
        /// Nothing new.
        case upToDate
        /// New images were pulled. `applied` is true when the running
        /// containers were recreated with them.
        case updated(images: [String], applied: Bool)
    }

    /// Seconds between the automatic background checks.
    static let dailyInterval: TimeInterval = 24 * 60 * 60

    private static let lastCheckKey = "lastUpdateCheck"

    static var lastCheck: Date? {
        get { UserDefaults.standard.object(forKey: lastCheckKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: lastCheckKey) }
    }

    static var isDailyCheckDue: Bool {
        guard let last = lastCheck else { return true }
        return Date().timeIntervalSince(last) >= dailyInterval
    }

    /// Pulls the images. If one changed and Suwayomi is running, runs
    /// `compose up -d`, which recreates only the changed containers.
    /// A stopped server isn't started: the next Start uses the new images.
    static func run() async throws -> Outcome {
        let images = try await Docker.composeImages()
        var before: [String: String] = [:]
        for image in images { before[image] = await Docker.imageID(image) }

        try await Docker.pull()
        lastCheck = Date()

        var changed: [String] = []
        for image in images where await Docker.imageID(image) != before[image] {
            changed.append(image)
        }
        guard !changed.isEmpty else { return .upToDate }

        let running = await Docker.containerState(Paths.containerName) == "running"
        if running { try await Docker.up() }
        return .updated(images: changed.map(shortName), applied: running)
    }

    /// "ghcr.io/suwayomi/tachidesk" → "tachidesk", without a ":tag".
    private static func shortName(_ image: String) -> String {
        let last = image.split(separator: "/").last.map(String.init) ?? image
        return last.split(separator: ":").first.map(String.init) ?? last
    }
}
