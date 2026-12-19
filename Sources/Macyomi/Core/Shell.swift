import Foundation

/// Result of a finished command.
struct CommandResult: Sendable {
    let status: Int32
    let output: String

    var ok: Bool { status == 0 }
}

/// Runs command-line tools. Mac apps don't get the shell's PATH, so every
/// tool is called by its full path and PATH is set for Docker's helpers.
enum Shell {
    static let docker = "/usr/local/bin/docker"

    private static let environment: [String: String] = {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = [
            "/usr/local/bin",
            "/Applications/Docker.app/Contents/Resources/bin",
            "/opt/homebrew/bin",
            "/usr/bin", "/bin", "/usr/sbin", "/sbin",
        ].joined(separator: ":")
        return env
    }()

    /// Runs a tool off the main thread and returns its exit status and output.
    static func run(
        _ tool: String, _ arguments: [String], in directory: URL? = nil
    ) async -> CommandResult {
        await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.currentDirectoryURL = directory
            process.environment = environment
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do {
                try process.run()
            } catch {
                return CommandResult(status: -1, output: error.localizedDescription)
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let text = String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return CommandResult(status: process.terminationStatus, output: text)
        }.value
    }

    static func docker(_ arguments: String...) async -> CommandResult {
        await run(docker, arguments)
    }
}
