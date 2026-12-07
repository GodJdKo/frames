// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Frames",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "FramesCore"),
        .executableTarget(name: "Frames", dependencies: ["FramesCore"]),
        .testTarget(name: "FramesCoreTests", dependencies: ["FramesCore"]),
    ]
)
