// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulsePersistence",
    defaultLocalization: "fr",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "PulsePersistence", targets: ["PulsePersistence"])
    ],
    dependencies: [
        .package(path: "../PulseDomain")
    ],
    targets: [
        .target(
            name: "PulsePersistence",
            dependencies: ["PulseDomain"],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PulsePersistenceTests",
            dependencies: ["PulsePersistence", .product(name: "PulseLocaleTesting", package: "PulseDomain"),
                           .product(name: "PulseRepositoryContracts", package: "PulseDomain")],
            resources: [.copy("Fixtures")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
