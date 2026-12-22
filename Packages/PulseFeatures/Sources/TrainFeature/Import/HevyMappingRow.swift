import PulseDesignSystem
import PulseServices
import SwiftUI

/// Un nom de Hevy : son nombre de séances et de séries, et ce qu'il devient. Toucher ouvre le menu du choix. Une ligne de
/// `PulseListCard` : la carte et les filets sont ceux de la section.
struct HevyMappingRow: View {
    let summary: HevyNameSummary
    let choiceLabel: String
    let isIgnored: Bool
    let needsReview: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PulseSpacing.md) {
                VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                    Text(summary.name)
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                        .multilineTextAlignment(.leading)
                    Text(counts)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                    HStack(spacing: PulseSpacing.sm) {
                        Text(choiceLabel)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isIgnored ? PulsePalette.text2 : PulsePalette.text)
                            .multilineTextAlignment(.leading)
                        if needsReview {
                            Badge(text: String(localized: "À vérifier", bundle: .module), color: PulsePalette.text2)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
            }
            // Une ligne à vérifier n'a plus de carte à cerner : elle prend le fond léger, d'un bord à l'autre de la section.
            .pulseListRow(tinted: needsReview)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(String(localized: "Change l'exercice associé", bundle: .module))
        .accessibilityAddTraits(.isButton)
    }

    private var counts: String {
        TrainText.mappingCounts(sessions: summary.sessionCount, sets: summary.setCount)
    }

    private var accessibilityText: String {
        TrainText.mappingRowSpoken(name: summary.name, sessions: summary.sessionCount, sets: summary.setCount,
                                   choice: choiceLabel, needsReview: needsReview)
    }
}
