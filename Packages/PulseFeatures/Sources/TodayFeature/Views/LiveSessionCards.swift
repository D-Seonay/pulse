import PulseDesignSystem
import SwiftUI

/// Today's session is done: its recap (duration, sets, tonnage, records) in place of « Démarrer ».
struct DoneSessionCard: View {
    let card: DoneCard

    var body: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.md) {
            SessionCardHeader(title: card.title)
            VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                Label(String(localized: "Séance faite", bundle: .module), systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.ok)
                Text(card.statsText)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(PulsePalette.text)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(card.spokenLabel)
            .accessibilityIdentifier(TodayIdentifiers.sessionDone)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A session is in progress. « Reprendre la séance » is docked at the bottom of the Today tab (`TodayPrimaryAction`); while the
/// check-in is pending, nothing is docked and the card carries it as secondary (`onResume`, `nil` otherwise).
struct ResumeSessionCard: View {
    let title: String
    let onResume: (() -> Void)?

    var body: some View {
        SessionCardHeader(title: title)
        Text(String(localized: "Séance en cours", bundle: .module))
            .font(.subheadline)
            .foregroundStyle(PulsePalette.text2)
        if let onResume {
            Button(String(localized: "Reprendre la séance", bundle: .module), action: onResume)
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(TodayIdentifiers.sessionResume)
        }
    }
}
