// swift-tools-version: 6.2
import PackageDescription

let domain = Target.Dependency.product(name: "PulseDomain", package: "PulseDomain")
let recoveryEngine = Target.Dependency.product(name: "PulseRecoveryEngine", package: "PulseRecoveryEngine")
let content = Target.Dependency.product(name: "PulseContent", package: "PulseContent")
let watchLink = Target.Dependency.product(name: "PulseWatchLink", package: "PulseWatchLink")
let designSystem = Target.Dependency.product(name: "PulseDesignSystem", package: "PulseDesignSystem")
/// Tests seulement : français fixé dans le processus de test, et lecture en anglais à la demande (#95).
let localeTesting = Target.Dependency.product(name: "PulseLocaleTesting", package: "PulseDomain")

let package = Package(
    name: "PulseFeatures",
    // Reste "fr" : la langue de secours (anglais) vient de l'app, que les modules suivent. Les clés françaises sans valeur
    // explicite ne produisent pas de fr.lproj ; en "en", un iPhone en français lirait ces textes en anglais.
    defaultLocalization: "fr",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "PulseServices", targets: ["PulseServices"]),
        .library(name: "CheckInFeature", targets: ["CheckInFeature"]),
        .library(name: "LiveSessionFeature", targets: ["LiveSessionFeature"]),
        .library(name: "NightFeature", targets: ["NightFeature"]),
        .library(name: "OnboardingFeature", targets: ["OnboardingFeature"]),
        .library(name: "PhotosFeature", targets: ["PhotosFeature"]),
        .library(name: "PlanningFeature", targets: ["PlanningFeature"]),
        .library(name: "ProfileFeature", targets: ["ProfileFeature"]),
        .library(name: "RunFeature", targets: ["RunFeature"]),
        .library(name: "StatsFeature", targets: ["StatsFeature"]),
        .library(name: "SupplementsFeature", targets: ["SupplementsFeature"]),
        .library(name: "TodayFeature", targets: ["TodayFeature"]),
        .library(name: "TrainFeature", targets: ["TrainFeature"]),
        .library(name: "WidgetFeature", targets: ["WidgetFeature"])
    ],
    dependencies: [
        .package(path: "../PulseDomain"),
        .package(path: "../PulseRecoveryEngine"),
        .package(path: "../PulseContent"),
        .package(path: "../PulseDesignSystem"),
        .package(path: "../PulseWatchLink")
    ],
    targets: [
        .target(
            name: "PulseServices",
            dependencies: [domain, recoveryEngine, content, watchLink],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "CheckInFeature",
            dependencies: [domain, recoveryEngine, designSystem],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "LiveSessionFeature",
            dependencies: ["PulseServices", "TrainFeature", "SupplementsFeature", "PhotosFeature", domain, recoveryEngine, content,
                           designSystem],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "NightFeature",
            dependencies: ["PulseServices", designSystem, domain],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "OnboardingFeature",
            dependencies: ["PulseServices", "CheckInFeature", "TrainFeature", designSystem, domain, content],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "PhotosFeature",
            dependencies: ["PulseServices", designSystem, domain],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "PlanningFeature",
            dependencies: ["PulseServices", "TrainFeature", "RunFeature", "PhotosFeature", designSystem, domain, content],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "ProfileFeature",
            dependencies: ["PulseServices", "CheckInFeature", "StatsFeature", "SupplementsFeature", "TrainFeature", "PhotosFeature",
                           designSystem, domain, recoveryEngine, content],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "RunFeature",
            dependencies: ["PulseServices", "PhotosFeature", designSystem, domain],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "StatsFeature",
            dependencies: ["PulseServices", "TrainFeature", "NightFeature", designSystem, domain, recoveryEngine, content],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "SupplementsFeature",
            dependencies: ["PulseServices", designSystem, domain],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "TodayFeature",
            dependencies: ["PulseServices", "CheckInFeature", "SupplementsFeature", "NightFeature", designSystem, domain, recoveryEngine,
                           content],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "TrainFeature",
            dependencies: ["PulseServices", "PhotosFeature", domain, recoveryEngine, content, designSystem],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "WidgetFeature",
            dependencies: [domain, designSystem],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Le code partagé par plusieurs cibles de test ; hors des produits, l'app ne peut pas le lier.
        .target(
            name: "PulseTestSupport",
            dependencies: [domain],
            path: "Tests/PulseTestSupport",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PulseServicesTests",
            dependencies: [localeTesting, "PulseTestSupport", "PulseServices", domain, recoveryEngine, content, watchLink],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "CheckInFeatureTests",
            dependencies: [localeTesting, "CheckInFeature", domain],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "LiveSessionFeatureTests",
            dependencies: [localeTesting, "PulseTestSupport", "LiveSessionFeature", "TrainFeature", "PhotosFeature", "PulseServices",
                           designSystem, domain, recoveryEngine, content, watchLink],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "NightFeatureTests",
            dependencies: [localeTesting, "NightFeature", "PulseServices", designSystem, domain],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "OnboardingFeatureTests",
            dependencies: [localeTesting, "OnboardingFeature", "PulseServices", "CheckInFeature", domain, content],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PhotosFeatureTests",
            dependencies: [localeTesting, "PulseTestSupport", "PhotosFeature", "PulseServices", designSystem, domain],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "PlanningFeatureTests",
            dependencies: [localeTesting, "PulseTestSupport", "PlanningFeature", "TrainFeature", "PhotosFeature", "PulseServices", domain,
                           content],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "ProfileFeatureTests",
            dependencies: [localeTesting, "ProfileFeature", "PulseServices", designSystem, domain, content],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "RunFeatureTests",
            dependencies: [localeTesting, "PulseTestSupport", "RunFeature", "PhotosFeature", "PulseServices", designSystem, domain],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "StatsFeatureTests",
            dependencies: [localeTesting, "StatsFeature", "PulseServices", designSystem, domain, content],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "SupplementsFeatureTests",
            dependencies: [localeTesting, "SupplementsFeature", "PulseServices", domain],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TodayFeatureTests",
            dependencies: [localeTesting, "TodayFeature", "PulseServices", "CheckInFeature", domain, recoveryEngine, content, designSystem],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TrainFeatureTests",
            dependencies: [localeTesting, "PulseTestSupport", "TrainFeature", "PhotosFeature", "PulseServices", domain, content,
                           designSystem],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "WidgetFeatureTests",
            dependencies: [localeTesting, "WidgetFeature", domain],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
