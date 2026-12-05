// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MagicBox",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "JSONCore"),
        .target(name: "MagicBoxKit", dependencies: ["JSONCore"]),
        .executableTarget(name: "MagicBox", dependencies: ["MagicBoxKit"]),
        .testTarget(name: "JSONCoreTests", dependencies: ["JSONCore"]),
        .testTarget(name: "MagicBoxKitTests", dependencies: ["MagicBoxKit"]),
    ]
)
