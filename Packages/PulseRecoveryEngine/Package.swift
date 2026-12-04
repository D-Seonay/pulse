// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseRecoveryEngine",
    // Reste "fr" : la langue de secours (anglais) vient de l'app, que les modules suivent. Les clés françaises sans valeur
    // explicite ne produisent pas de fr.lproj ; en "en", un iPhone en français lirait ces textes en anglais.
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
