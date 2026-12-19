import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Darwin

/// Access from other devices on the same network: the bind address in .env,
/// the Mac's network address, a QR code for it, and the firewall state.
enum LANAccess {
    static let localOnly = "127.0.0.1"
    static let allNetworks = "0.0.0.0"
    private static let key = "MACYOMI_BIND"

    /// True when .env publishes the port on every network interface.
    static var isEnabled: Bool { (EnvFile.value(key) ?? localOnly) == allNetworks }

    /// Writes MACYOMI_BIND to .env and keeps any other lines.
    static func setEnabled(_ on: Bool) throws {
        try EnvFile.set(key, on ? allNetworks : localOnly)
    }

    /// The Mac's IPv4 address on Wi-Fi or Ethernet (en0 first), or nil when
    /// it has none. Link-local 169.254.x.x addresses are skipped.
    static func networkAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }

        var found: [String: String] = [:]
        let needed = Int32(IFF_UP | IFF_RUNNING)
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(entry.pointee.ifa_flags)
            guard let address = entry.pointee.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET),
                  flags & needed == needed, flags & Int32(IFF_LOOPBACK) == 0
            else { continue }
            let name = String(cString: entry.pointee.ifa_name)
            guard name.hasPrefix("en"), found[name] == nil else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len),
                              &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0
            else { continue }
            let ip = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if !ip.hasPrefix("169.254.") { found[name] = ip }
        }
        // en0 before en1 before en10.
        return found.min {
            ($0.key.count, $0.key) < ($1.key.count, $1.key)
        }?.value
    }

    /// True when the macOS application firewall is on. It can block phones
    /// from reaching Docker Desktop until Docker is allowed.
    static func firewallEnabled() async -> Bool {
        let result = await Shell.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"])
        return result.ok && result.output.localizedCaseInsensitiveContains("enabled")
    }

    /// A sharp QR code for a URL, drawn without smoothing.
    static func qrCode(for text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cgImage = CIContext().createCGImage(output, from: output.extent)
        else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: output.extent.width / 2,
                                                      height: output.extent.height / 2))
    }
}
