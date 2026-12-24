import PulseDesignSystem
import PulseRecoveryEngine
import SwiftUI

/// « Hier soir » (issue #145): what marked the previous evening, entered or detected, when its usual gap to the
/// next day is clear. A reminder, never a cause: nothing changes the score or the session.
struct WhyEveningSection: View {
    let impacts: [TagImpact]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(String(localized: "Hier soir", bundle: .module))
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
