// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseDomain",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "PulseDomain", targets: ["PulseDomain"]),
        // Tests only: French fixed in the test process, and reading in English on demand (#95).
        .library(name: "PulseLocaleTesting", targets: ["PulseLocaleTesting"]),
        // Tests only: the same checks for a real repository and for its in-memory fake (#216).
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
