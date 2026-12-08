// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HapticTyping",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "HapticCore"),
        .executableTarget(name: "HapticTyping", dependencies: ["HapticCore"]),
        .executableTarget(name: "haptic", dependencies: ["HapticCore"]),
        .testTarget(name: "HapticCoreTests", dependencies: ["HapticCore"]),
    ],
    swiftLanguageModes: [.v5]
)
