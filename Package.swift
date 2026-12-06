// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MagicBox",
    platforms: [.macOS(.v26)],
    dependencies: [
        // YAML 解析与生成（MIT）
        .package(url: "https://github.com/jpsim/Yams.git", exact: "6.3.0"),
    ],
    targets: [
        .target(name: "JSONCore"),
        .target(name: "MagicBoxKit", dependencies: ["JSONCore", .product(name: "Yams", package: "Yams")]),
        .executableTarget(name: "MagicBox", dependencies: ["MagicBoxKit"]),
        .testTarget(name: "JSONCoreTests", dependencies: ["JSONCore"]),
        .testTarget(name: "MagicBoxKitTests", dependencies: ["MagicBoxKit"]),
    ]
)
