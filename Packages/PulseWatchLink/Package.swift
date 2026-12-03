// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseWatchLink",
    defaultLocalization: "fr",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "PulseWatchLink", targets: ["PulseWatchLink"])
    ],
    targets: [
        .target(
            name: "PulseWatchLink",
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PulseWatchLinkTests",
            dependencies: ["PulseWatchLink"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
