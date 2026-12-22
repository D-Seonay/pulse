import PulseDesignSystem
import PulseServices
import SwiftUI

/// La fin d'un bloc (#247) : son bilan (séances faites, records battus) et deux choix, relancer un bloc de même durée à partir
/// du lundi suivant, ou plus tard.
struct BlockEndCard: View {
    let review: BlockReview
    /// L'échec de la relance, juste au-dessus des boutons.
    var errorMessage: String?
    var isRelaunching = false
    let onRelaunch: () -> Void
    let onLater: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                Text(String(localized: "Bloc terminé", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                    .accessibilityAddTraits(.isHeader)
                Text(TodayModel.blockReviewMessage(review))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(String(localized: "Un nouveau bloc reprend la même durée, à partir du lundi suivant.", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                buttons
            }
        }
        .accessibilityIdentifier(TodayIdentifiers.blockEnd)
        .pulseAnnounceError(errorMessage)
    }

    /// Côte à côte, empilés aux tailles d'accessibilité. Relancer est ce que la carte propose (#247) : le bouton plein ; « Plus
    /// tard » reste secondaire, le bloc se relance aussi depuis l'éditeur de programme.
    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: PulseSpacing.sm))
            : AnyLayout(HStackLayout(spacing: PulseSpacing.sm))
        return layout {
            Button(String(localized: "Relancer un bloc", bundle: .module), action: onRelaunch)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier(TodayIdentifiers.blockRelaunch)
            Button(String(localized: "Plus tard", bundle: .module), action: onLater)
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(TodayIdentifiers.blockLater)
        }
        .disabled(isRelaunching)
    }
}
