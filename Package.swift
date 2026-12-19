// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Macyomi",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Macyomi", path: "Sources/Macyomi")
    ]
)
