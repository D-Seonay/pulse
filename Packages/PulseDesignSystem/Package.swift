// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseDesignSystem",
    // Reste "fr" : la langue de secours (anglais) vient de l'app, que les modules suivent. Les clés françaises sans valeur
    // explicite ne produisent pas de fr.lproj ; en "en", un iPhone en français lirait ces textes en anglais.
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
