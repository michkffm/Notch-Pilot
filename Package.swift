// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "NotchPilot",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PilotCore"),
        .executableTarget(name: "NotchPilot", dependencies: ["PilotCore"]),
        .testTarget(name: "PilotCoreTests", dependencies: ["PilotCore"])
    ]
)
