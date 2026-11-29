// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "NotchPilot",
    defaultLocalization: "de",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PilotCore"),
        .executableTarget(name: "NotchPilot", dependencies: ["PilotCore"], exclude: ["NotchPilot.entitlements", "Resources/InfoPlist.xcstrings"], resources: [.process("Resources/Localizable.xcstrings"), .copy("Resources/AuthorAvatar.png")]),
        .testTarget(name: "PilotCoreTests", dependencies: ["PilotCore"])
    ]
)
