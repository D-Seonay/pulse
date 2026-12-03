import SwiftUI

/// L'app Apple Watch (spec V2c §4.3) : elle suit la séance démarrée sur l'iPhone. Le délégué construit le modèle et ses
/// adaptateurs (lien avec l'iPhone, séance HealthKit) ; `RootView` dessine l'écran que le modèle choisit.
@main
struct PulseWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: PulseWatchAppDelegate

    var body: some Scene {
        WindowGroup {
            RootView(model: delegate.model)
        }
    }
}
