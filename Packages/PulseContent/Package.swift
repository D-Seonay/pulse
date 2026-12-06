// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseContent",
    // Reste "fr" : la langue de secours (anglais) vient de l'app, que les modules suivent. Les clés françaises sans valeur
    // explicite ne produisent pas de fr.lproj ; en "en", un iPhone en français lirait ces textes en anglais.
    defaultLocalization: "fr",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "PulseContent", targets: ["PulseContent"])
    ],
    dependencies: [
        .package(path: "../PulseDomain")
    ],
    targets: [
        .target(
            name: "PulseContent",
            dependencies: ["PulseDomain"],
            resources: [
                .process("Resources/Localizable.xcstrings"),
                .process("Resources/exercises.json"),
                .process("Resources/exercise-illustrations.json"),
                .process("Resources/hevy-exercises.json"),
                .process("Resources/programs.json"),
                .copy("Resources/Programs")
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PulseContentTests",
            dependencies: ["PulseContent", .product(name: "PulseLocaleTesting", package: "PulseDomain")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
