// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "grok-bot-keeper",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "grok-bot-keeper", targets: ["grok-bot-keeper"]),
        .library(name: "UpdaterCore", targets: ["UpdaterCore"]),
    ],
    targets: [
        .target(
            name: "UpdaterCore",
            path: "Sources/UpdaterCore"
        ),
        .executableTarget(
            name: "grok-bot-keeper",
            dependencies: ["UpdaterCore"],
            path: "Sources/grok-bot-keeper"
        ),
        .testTarget(
            name: "UpdaterCoreTests",
            dependencies: ["UpdaterCore"],
            path: "Tests/UpdaterCoreTests"
        ),
    ]
)
