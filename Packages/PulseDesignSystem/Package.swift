// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseDesignSystem",
    // Keep "fr": the fallback language (English) comes from the app, which the modules follow. French keys without an
    // explicit value produce no fr.lproj; with "en", a French iPhone would read these texts in English.
    defaultLocalization: "fr",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "PulseDesignSystem", targets: ["PulseDesignSystem"])
    ],
    dependencies: [
        .package(path: "../PulseDomain")
    ],
    targets: [
        .target(
            name: "PulseDesignSystem",
            dependencies: ["PulseDomain"],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PulseDesignSystemTests",
            dependencies: ["PulseDesignSystem", .product(name: "PulseLocaleTesting", package: "PulseDomain")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
