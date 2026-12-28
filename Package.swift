// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Sip",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Sip", swiftSettings: [.unsafeFlags(["-Osize"], .when(configuration: .release))])
    ]
)
