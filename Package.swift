// swift-tools-version:6.0
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "GladisFox",
    platforms: [.macOS(.v15)],
    targets: [
        // Pure logic and art: sprites, world model, navigation, behavior, protocol. Unit tested.
        .target(name: "FoxCore", swiftSettings: v5),
        // The menu bar app that shows the fox.
        .executableTarget(name: "GladisFox", dependencies: ["FoxCore"], swiftSettings: v5),
        // CLI that Gladis (or you) uses to command the fox.
        .executableTarget(name: "fox", dependencies: ["FoxCore"], swiftSettings: v5),
        // Development: renders every pose to a PNG sprite sheet.
        .executableTarget(name: "foxsheet", dependencies: ["FoxCore"], swiftSettings: v5),
        .testTarget(name: "FoxCoreTests", dependencies: ["FoxCore"], swiftSettings: v5),
    ]
)
