import Foundation

/// Reads and writes KEY=value lines in the Compose project's .env file,
/// keeping every other line as it is.
enum EnvFile {
    static func value(_ key: String) -> String? {
        guard let text = try? String(contentsOf: Paths.envFile, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n") where line.hasPrefix(key + "=") {
            let value = line.dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
            return value.isEmpty ? nil : value
        }
        return nil
    }

    /// Sets a key, or removes it when `value` is nil.
    static func set(_ key: String, _ value: String?) throws {
        let existing = (try? String(contentsOf: Paths.envFile, encoding: .utf8)) ?? ""
        var lines = existing.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !$0.hasPrefix(key + "=") }
        while lines.last == "" { lines.removeLast() }
        if let value { lines.append("\(key)=\(value)") }
        try FileManager.default.createDirectory(at: Paths.supportFolder, withIntermediateDirectories: true)
        let text = lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
        try text.write(to: Paths.envFile, atomically: true, encoding: .utf8)
    }
}
