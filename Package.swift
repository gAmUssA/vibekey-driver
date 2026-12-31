// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VibeKey",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "VibeKey", targets: ["VibeKey"]),
    ],
    targets: [
        .target(name: "VibeKeyCore"),
        .executableTarget(name: "VibeKey", dependencies: ["VibeKeyCore"]),
        .testTarget(name: "VibeKeyCoreTests", dependencies: ["VibeKeyCore"]),
        .testTarget(name: "VibeKeyTests", dependencies: ["VibeKey", "VibeKeyCore"]),
    ]
)
