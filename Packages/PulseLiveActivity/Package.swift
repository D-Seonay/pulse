// swift-tools-version: 6.2
import PackageDescription

/// The session Live Activity, shared between the app and `PulseWidgets`: ActivityKit and AppIntents, iOS only.
let package = Package(
    name: "PulseLiveActivity",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "PulseLiveActivity", targets: ["PulseLiveActivity"])
    ],
    targets: [
        .target(
            name: "PulseLiveActivity",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
