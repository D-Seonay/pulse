import LiveSessionFeature
import PulseDesignSystem
import PulseServices
import SwiftUI

/// Le bandeau « Reprendre la séance » en haut des onglets avant iOS 26.1 (ensuite, `ResumeSessionAccessory` sous les onglets),
/// quand une séance est en cours sans être à l'écran (après une relance) : son titre, sa durée et son avancement ; pendant un
/// repos, l'anneau, « Repos », la série suivante et le temps restant (`ResumeSessionLabel`). Dessous, « Reprendre » et
/// « Abandonner », confirmé, qui garde les séries validées (spec M4 §16).
struct ResumeSessionBar: View {
    /// Ce que le test d'interface touche pour reprendre la séance après un arrêt forcé.
    static let resumeIdentifier = "session.resume"

    /// La séance en cours, lue du coordinateur : une série validée ailleurs (Live Activity) la change.
    let session: LiveSession
    let onResume: () -> Void
    let onAbandon: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var confirmsAbandon = false

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                // VoiceOver lit le bandeau en un élément, sur « Reprendre » : le texte ne se lit pas une seconde fois.
                ResumeSessionLabel(session: session, style: .card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                buttons
            }
        }
        .accessibilityIdentifier(LiveSessionIdentifiers.resumeBanner)
        .confirmationDialog(String(localized: "Abandonner la séance ?"), isPresented: $confirmsAbandon,
                            titleVisibility: .visible) {
            Button(String(localized: "Abandonner"), role: .destructive, action: onAbandon)
            Button(String(localized: "Continuer la séance"), role: .cancel) {}
        } message: {
            Text(String(localized: "Les séries validées sont gardées, les autres ne sont pas enregistrées."))
        }
    }

    /// Côte à côte, l'un sous l'autre aux tailles de texte d'accessibilité.
    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button(String(localized: "Reprendre"), action: onResume)
                .buttonStyle(PrimaryButtonStyle())
                .resumeSessionSpoken(session)
            Button(String(localized: "Abandonner")) { confirmsAbandon = true }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityLabel(String(localized: "Abandonner la séance"))
                .accessibilityIdentifier(LiveSessionIdentifiers.abandonBannerButton)
        }
    }
}

#if DEBUG
extension ResumeSessionBar {
    /// Une séance de 30 minutes, pour les aperçus du bandeau et de l'accessoire.
    static var previewSession: LiveSession {
        LiveSession(title: "Push", startedAt: Date(timeIntervalSinceNow: -1_800), lastActionAt: Date())
    }
}

#Preview("Reprendre la séance, accessibilité 3") {
    ResumeSessionBar(session: ResumeSessionBar.previewSession, onResume: {}, onAbandon: {})
        .padding()
        .background(PulsePalette.background)
        .dynamicTypeSize(.accessibility3)
}

#Preview("Reprendre la séance") {
    ResumeSessionBar(session: ResumeSessionBar.previewSession, onResume: {}, onAbandon: {})
        .padding()
        .background(PulsePalette.background)
}
#endif
