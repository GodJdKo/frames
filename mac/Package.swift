// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Frames",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Merges the library between devices (docs/sync.md).
        .package(url: "https://github.com/automerge/automerge-swift", exact: "0.7.2"),
    ],
    targets: [
        .target(name: "FramesCore", dependencies: [.product(name: "Automerge", package: "automerge-swift")]),
        .executableTarget(name: "Frames", dependencies: ["FramesCore"]),
        .testTarget(name: "FramesCoreTests", dependencies: ["FramesCore"]),
    ]
)
