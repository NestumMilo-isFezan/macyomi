import AppKit
import Foundation

/// Talks to Docker Desktop and the "macyomi" Compose project.
enum Docker {
    /// True when the Docker engine answers.
    static func isRunning() async -> Bool {
        await version() != nil
    }

    /// The engine version, or nil when Docker isn't answering.
    static func version() async -> String? {
        let result = await Shell.docker("info", "--format", "{{.ServerVersion}}")
        return result.ok ? result.output : nil
    }

    /// Opens Docker Desktop if needed and waits until the engine answers.
    static func ensureRunning(timeout: TimeInterval = 180) async throws {
        if await isRunning() { return }
        _ = await Shell.run("/usr/bin/open", ["-g", "-a", "Docker"])
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            try await Task.sleep(for: .seconds(2))
            if await isRunning() { return }
        }
        throw MacyomiError.dockerDidNotStart
    }

    /// A container's state: "running", "exited", "restarting", …,
    /// or nil when the container doesn't exist.
    static func containerState(_ name: String) async -> String? {
        let result = await Shell.docker("inspect", "--format", "{{.State.Status}}", name)
        return result.ok ? result.output : nil
    }

    @discardableResult
    private static func compose(_ arguments: String...) async throws -> String {
        var base = ["compose", "-p", Paths.projectName, "-f", Paths.composeFile.path]
        if FileManager.default.fileExists(atPath: Paths.tunnelComposeFile.path) {
            base += ["-f", Paths.tunnelComposeFile.path]
        }
        let result = await Shell.run(Shell.docker, base + arguments)
        if !result.ok { throw MacyomiError.command(lastLine(result.output)) }
        return result.output
    }

    static func up() async throws { try await compose("up", "-d") }
    static func stop() async throws { try await compose("stop") }
    static func restart() async throws { try await compose("restart") }
    static func pull() async throws { try await compose("pull", "--quiet") }

    /// Stops or starts one service of the project, such as "suwayomi".
    static func stopService(_ service: String) async throws { try await compose("stop", service) }
    static func startService(_ service: String) async throws { try await compose("start", service) }
    /// Stops and removes both tunnel containers. The profiles are named here
    /// because they're already off in .env when this runs.
    static func removeTunnel() async throws {
        var arguments: [String] = []
        for mode in Tunnel.allModes { arguments += ["--profile", mode.profile] }
        arguments += ["rm", "--stop", "--force"] + Tunnel.allModes.map(\.service)
        let base = ["compose", "-p", Paths.projectName, "-f", Paths.composeFile.path,
                    "-f", Paths.tunnelComposeFile.path]
        let result = await Shell.run(Shell.docker, base + arguments)
        if !result.ok { throw MacyomiError.command(lastLine(result.output)) }
    }

    /// Creates or recreates one service if its settings changed, such as its port.
    static func upService(_ service: String) async throws { try await compose("up", "-d", service) }

    /// The image references in compose.yaml.
    static func composeImages() async throws -> [String] {
        try await compose("config", "--images")
            .split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    /// The local image ID for a reference, or nil when it isn't pulled.
    static func imageID(_ image: String) async -> String? {
        let result = await Shell.docker("image", "inspect", "--format", "{{.Id}}", image)
        return result.ok ? result.output : nil
    }

    /// Memory use per running container name, in bytes.
    static func memoryUse(_ names: [String]) async -> [String: Int64] {
        let result = await Shell.run(Shell.docker,
            ["stats", "--no-stream", "--format", "{{.Name}}\t{{.MemUsage}}"] + names)
        guard result.ok else { return [:] }
        var use: [String: Int64] = [:]
        for line in result.output.split(separator: "\n") {
            let parts = line.split(separator: "\t")
            guard parts.count == 2,
                  let used = parts[1].split(separator: "/").first,
                  let bytes = parseBytes(used.trimmingCharacters(in: .whitespaces))
            else { continue }
            use[String(parts[0])] = bytes
        }
        return use
    }

    /// "614.6MiB" → bytes. Docker prints B, KiB, MiB, GiB (and kB, MB, GB).
    private static func parseBytes(_ text: String) -> Int64? {
        let units: [(String, Double)] = [
            ("GiB", 1_073_741_824), ("MiB", 1_048_576), ("KiB", 1_024),
            ("GB", 1e9), ("MB", 1e6), ("kB", 1e3), ("B", 1),
        ]
        for (unit, factor) in units where text.hasSuffix(unit) {
            guard let value = Double(text.dropLast(unit.count)) else { return nil }
            return Int64(value * factor)
        }
        return nil
    }

    private static func lastLine(_ text: String) -> String {
        text.split(separator: "\n").last.map(String.init) ?? text
    }
}

/// Plain HTTP check of the WebUI port. Any HTTP answer counts, because the
/// GraphQL API needs a login and can't be used for status.
enum WebCheck {
    /// No cache or cookies: the check only needs to know that the port answers.
    private static let session = URLSession(configuration: .ephemeral)

    static func isUp() async -> Bool {
        var request = URLRequest(url: Paths.webURL)
        request.timeoutInterval = 2
        do {
            let (_, response) = try await session.data(for: request)
            return response is HTTPURLResponse
        } catch {
            return false
        }
    }
}
