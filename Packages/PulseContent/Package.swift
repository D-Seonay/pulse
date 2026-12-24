// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseContent",
    // Keep "fr": the fallback language (English) comes from the app, which the modules follow. French keys without an
    // explicit value produce no fr.lproj; with "en", a French iPhone would read these texts in English.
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
