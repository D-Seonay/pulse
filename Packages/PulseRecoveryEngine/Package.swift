// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseRecoveryEngine",
    // Stays "fr": the fallback language (English) comes from the app, which the modules follow. French keys without an explicit
    // value do not produce an fr.lproj; with "en", an iPhone in French would read these texts in English.
    defaultLocalization: "fr",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "PulseRecoveryEngine", targets: ["PulseRecoveryEngine"])
    ],
    dependencies: [
        .package(path: "../PulseDomain")
    ],
    targets: [
        .target(
            name: "PulseRecoveryEngine",
            dependencies: ["PulseDomain"],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PulseRecoveryEngineTests",
            dependencies: ["PulseRecoveryEngine", .product(name: "PulseLocaleTesting", package: "PulseDomain")],
            resources: [.copy("Fixtures")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
