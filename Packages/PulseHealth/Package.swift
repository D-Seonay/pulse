// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseHealth",
    // Stays "fr": the fallback language (English) comes from the app, which the modules follow. French keys with no explicit
    // value produce no fr.lproj; with "en", an iPhone in French would read these texts in English.
    defaultLocalization: "fr",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "PulseHealth", targets: ["PulseHealth"])
    ],
    dependencies: [
        .package(path: "../PulseDomain")
    ],
    targets: [
        .target(
            name: "PulseHealth",
            dependencies: ["PulseDomain"],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PulseHealthTests",
            dependencies: ["PulseHealth", .product(name: "PulseLocaleTesting", package: "PulseDomain")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
