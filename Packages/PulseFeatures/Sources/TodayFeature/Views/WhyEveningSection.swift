import PulseDesignSystem
import PulseRecoveryEngine
import SwiftUI

/// « Ta soirée d'hier » (issue #145) : ce qui a marqué la soirée de la veille, saisi ou détecté, quand son écart habituel au
/// lendemain est net. Un rappel, jamais une cause : rien ne change le score ni la séance.
struct WhyEveningSection: View {
    let impacts: [TagImpact]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(String(localized: "Ta soirée d'hier", bundle: .module))
            ObsidianCard {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(impacts) { impact in
                        Text(JournalText.lastEvening(impact))
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(String(localized: "Une moyenne sur tes 90 derniers jours, pas une cause. Elle ne change pas ton score.",
                                bundle: .module))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityIdentifier(TodayIdentifiers.whyEvening)
    }
}
