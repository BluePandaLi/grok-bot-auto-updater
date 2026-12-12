// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "grok-bot-auto-updater",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "grok-bot-updater", targets: ["grok-bot-updater"]),
        .library(name: "UpdaterCore", targets: ["UpdaterCore"]),
    ],
    targets: [
        .target(
            name: "UpdaterCore",
            path: "Sources/UpdaterCore"
        ),
        .executableTarget(
            name: "grok-bot-updater",
            dependencies: ["UpdaterCore"],
            path: "Sources/grok-bot-updater"
        ),
        .testTarget(
            name: "UpdaterCoreTests",
            dependencies: ["UpdaterCore"],
            path: "Tests/UpdaterCoreTests"
        ),
    ]
)
