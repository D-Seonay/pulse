import PulseDesignSystem
import PulseServices
import SwiftUI

/// The end of a block (#247): its recap (sessions done, records beaten) and two choices, restart a block of the same length
/// from the next Monday, or later.
struct BlockEndCard: View {
    let review: BlockReview
    /// The restart failure, right above the buttons.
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

    /// Side by side, stacked at accessibility sizes. Restarting is what the card offers (#247): the filled button; « Plus
    /// tard » stays secondary, the block can also be restarted from the program editor.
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
