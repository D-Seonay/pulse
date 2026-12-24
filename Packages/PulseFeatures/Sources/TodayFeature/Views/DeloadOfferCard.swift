import PulseDesignSystem
import PulseServices
import SwiftUI

/// The deload week offer (spec M6 §10): the ratio that stays high, what the deload changes, and two choices.
struct DeloadOfferCard: View {
    let offer: DeloadOffer
    /// The failure to save the choice, right above the buttons.
    var errorMessage: String?
    let onDecide: (Bool) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                Text(String(localized: "Semaine de décharge", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                    .accessibilityAddTraits(.isHeader)
                Text(Self.message(offer))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text)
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
        .accessibilityIdentifier(TodayIdentifiers.deloadOffer)
        // The message appears under the focus, on the card that stays there: the announcement follows its change.
        .pulseAnnounceError(errorMessage)
    }

    /// « Ta charge reste haute : ratio 1,62 deux jours de suite. … »
    static func message(_ offer: DeloadOffer) -> String {
        let ratio = PulseFormat.decimal(offer.ratio, maxFractionDigits: 2)
        return String(localized: """
            Ta charge reste haute : ratio \(ratio) deux jours de suite. Jusqu'à dimanche, 40 % de séries en moins et des charges \
            10 % plus basses laissent ton corps encaisser.
            """, bundle: .module)
    }

    /// Side by side, stacked at accessibility sizes. The deload is what Pulse recommends (spec M6 §10: the load stays
    /// high two days in a row): it is the filled button, « Pas cette fois » stays secondary.
    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: PulseSpacing.sm))
            : AnyLayout(HStackLayout(spacing: PulseSpacing.sm))
        return layout {
            Button(String(localized: "Commencer la décharge", bundle: .module)) { onDecide(true) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier(TodayIdentifiers.deloadAccept)
            Button(String(localized: "Pas cette fois", bundle: .module)) { onDecide(false) }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(TodayIdentifiers.deloadDecline)
        }
    }
}
