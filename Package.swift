// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LyricsBar",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "LyricsBar", targets: ["LyricsBar"])],
    targets: [
        .target(name: "LyricCore"),
        .executableTarget(name: "LyricsBar", dependencies: ["LyricCore"]),
        .testTarget(name: "LyricCoreTests", dependencies: ["LyricCore"])
    ]
)
