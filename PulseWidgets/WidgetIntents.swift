import AppIntents
import PulseLiveActivity

/// The Live Activity intents, also declared by the extension so its buttons find them; they run in the app
/// (`SessionIntentWiring`).
struct PulseWidgetIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [PulseLiveActivityIntents.self]
    }
}
