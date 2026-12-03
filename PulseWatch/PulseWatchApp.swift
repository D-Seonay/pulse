import PulseWatchLink
import SwiftUI

/// L'app Apple Watch (spec V2c §4.3) : elle suit la séance démarrée sur l'iPhone. Le délégué construit le modèle et ses
/// adaptateurs (lien avec l'iPhone, séance HealthKit) ; l'écran d'attente seulement pour l'instant, les écrans de séance et de
/// repos arrivent ensuite.
@main
struct PulseWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: PulseWatchAppDelegate

    var body: some Scene {
        WindowGroup {
            NoSessionView()
        }
    }
}

/// « Aucune séance en cours » : rien à suivre tant que l'iPhone n'a pas démarré de séance.
struct NoSessionView: View {
    var body: some View {
        // Défilable : au plus grand texte, les deux lignes dépassent l'écran.
        ScrollView {
            VStack(spacing: 6) {
                Text(WatchSessionText.noSession)
                    .font(.headline)
                Text(WatchSessionText.startOnPhone)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview {
    NoSessionView()
}

#Preview("Texte le plus grand") {
    NoSessionView()
        .dynamicTypeSize(.accessibility5)
}
