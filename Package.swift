// swift-tools-version: 5.9
import PackageDescription

let size: [SwiftSetting] = [.unsafeFlags(["-Osize"], .when(configuration: .release))]

let package = Package(
    name: "Sip",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Sip", swiftSettings: size),
        // Executado pelos hooks dos agentes; não depende do app estar aberto.
        .executableTarget(name: "sip-hook", path: "Sources/SipHook", swiftSettings: size),
    ]
)
