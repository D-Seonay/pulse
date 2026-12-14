import LiveSessionFeature
import PulseDesignSystem
import PulseServices
import SwiftUI

/// « Reprendre la séance » dans l'accessoire de la barre d'onglets (iOS 26.1), quand une séance est en cours sans être à l'écran.
/// Déplié au-dessus de la barre : le titre, la durée et l'avancement, « Reprendre » et la croix « Abandonner » ; pendant un repos,
/// l'anneau, « Repos », la série suivante et le temps restant. Replié dans la barre réduite par le défilement : « Repos · 0:48 »
/// ou le titre seul ; « Abandonner » reste dans le menu contextuel et dans les actions de VoiceOver. Le contenu est
/// `ResumeSessionLabel` (LiveSessionFeature) ; l'abandon se confirme dans les onglets, comme depuis le bandeau.
struct ResumeSessionAccessory: View {
    /// La séance en cours, lue du coordinateur : une série validée ailleurs (Live Activity) la change.
    let session: LiveSession
    let onResume: () -> Void
    /// Demande l'abandon : les onglets le confirment avant d'abandonner.
    let onAbandon: () -> Void
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var isInline: Bool { placement == .inline }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onResume) {
                ResumeSessionLabel(session: session, style: isInline ? .inline : .expanded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .resumeSessionSpoken(session)
            .accessibilityAction(named: Text(String(localized: "Abandonner la séance")), onAbandon)
            if !isInline {
                Button(action: onAbandon) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Abandonner la séance"))
                .accessibilityIdentifier(LiveSessionIdentifiers.abandonBannerButton)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, isInline ? 16 : 4)
        // L'accessoire a la hauteur fixe de la barre d'onglets : le texte s'y arrête aux grandes tailles, sur une ligne.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .contextMenu {
            Button(String(localized: "Abandonner la séance"), systemImage: "xmark", role: .destructive, action: onAbandon)
        }
        // Conteneur d'accessibilité, comme `ObsidianCard` : sans lui, l'identifiant du bandeau serait recopié sur les boutons
        // et masquerait `session.resume`, cherché par les tests d'interface.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(LiveSessionIdentifiers.resumeBanner)
    }
}

extension View {
    /// Un seul élément pour VoiceOver : « Reprendre la séance », puis « Push, 12 minutes, 4 séries sur 19 » ou « Push, repos,
    /// 48 secondes, ensuite… », lu à la demande. Le temps avance seul : `updatesFrequently` évite qu'il soit annoncé à
    /// chaque seconde.
    func resumeSessionSpoken(_ session: LiveSession) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Reprendre la séance"))
            .accessibilityValue(ResumeSessionLabel.spokenValue(for: session))
            .accessibilityAddTraits([.isButton, .updatesFrequently])
            .accessibilityIdentifier(ResumeSessionBar.resumeIdentifier)
    }
}

#if DEBUG
#Preview("Accessoire « Reprendre la séance »") {
    TabView {
        Tab("Aujourd'hui", systemImage: "sun.max") {
            Color.clear
        }
        Tab("Séance", systemImage: "dumbbell") {
            Color.clear
        }
    }
    .tabViewBottomAccessory {
        ResumeSessionAccessory(session: ResumeSessionBar.previewSession, onResume: {}, onAbandon: {})
    }
}
#endif
