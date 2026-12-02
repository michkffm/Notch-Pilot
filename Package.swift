// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "NotchPilot",
    defaultLocalization: "de",
    platforms: [.macOS(.v14)],
    dependencies: [.package(url: "https://github.com/weichsel/ZIPFoundation.git", revision: "e7048f0569f0ba37df26f8357f560b9d25e9a284")],
    targets: [
        .target(name: "PilotCore", dependencies: [.product(name: "ZIPFoundation", package: "ZIPFoundation")]),
        .executableTarget(name: "NotchPilot", dependencies: ["PilotCore"], exclude: ["NotchPilot.entitlements", "Resources/InfoPlist.xcstrings"], resources: [.process("Resources/Localizable.xcstrings"), .process("Resources/AppShortcuts.xcstrings"), .copy("Resources/AuthorAvatar.png"), .copy("Resources/ZIPFoundation-LICENSE.txt")]),
        .testTarget(name: "PilotCoreTests", dependencies: ["PilotCore", .product(name: "ZIPFoundation", package: "ZIPFoundation")])
    ]
)
