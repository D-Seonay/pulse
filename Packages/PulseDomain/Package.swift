// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseDomain",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "PulseDomain", targets: ["PulseDomain"]),
        // Tests seulement : français fixé dans le processus de test, et lecture en anglais à la demande (#95).
        .library(name: "PulseLocaleTesting", targets: ["PulseLocaleTesting"]),
        // Tests seulement : les mêmes vérifications pour un vrai dépôt et pour sa doublure en mémoire (#216).
        .library(name: "PulseRepositoryContracts", targets: ["PulseRepositoryContracts"])
    ],
    targets: [
        .target(
            name: "PulseDomain",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(name: "PulseLocalePin"),
        .target(
            name: "PulseLocaleTesting",
            dependencies: ["PulseDomain", "PulseLocalePin"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "PulseRepositoryContracts",
            dependencies: ["PulseDomain"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PulseDomainTests",
            dependencies: ["PulseDomain", "PulseLocaleTesting"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
