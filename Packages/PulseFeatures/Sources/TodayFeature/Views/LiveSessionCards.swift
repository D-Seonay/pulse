import PulseDesignSystem
import SwiftUI

/// La séance du jour est faite : son bilan (durée, séries, tonnage, records) à la place de « Démarrer ».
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

/// Une séance est en cours. « Reprendre la séance » est ancré en bas de l'accueil (`TodayPrimaryAction`) ; tant que le
/// check-in attend, rien n'est ancré et la carte le porte en secondaire (`onResume`, `nil` sinon).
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
