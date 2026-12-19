import PulseDesignSystem
import PulseRecoveryEngine
import SwiftUI

/// « Charge d'entraînement » : la zone du ratio aigu / chronique en pastille, la jauge et le conseil. Tant que l'historique
/// ne couvre pas 28 jours, un texte explique à la place quand la jauge apparaîtra.
struct LoadCard: View {
    let content: LoadCardContent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                header
                switch content {
                case .hidden:
                    Text(LoadCardContent.hiddenText)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                case .ratio(let value, let valueText, _, let advice):
                    LoadGauge(ratio: value, accessibilityLabel: content.accessibilityLabel ?? "")
                    Text(sentence(valueText: valueText, advice: advice))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
        }
    }

    /// Le titre et la pastille de zone ; la pastille passe sous le titre quand le texte grandit.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: PulseSpacing.sm) {
                title
                Spacer(minLength: 8)
                zoneBadge
            }
            VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                title
                zoneBadge
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: some View {
        Text(String(localized: "Charge d'entraînement", bundle: .module))
            .pulseEyebrow(PulsePalette.text2)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var zoneBadge: some View {
        if case .ratio(let value, _, let zoneTitle, _) = content {
            let tint = Self.tint(for: ACWRZone(ratio: value))
            Text(zoneTitle)
                .pulseEyebrow(tint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? PulseSpacing.xs : 0)
                .frame(minHeight: 24)
                .overlay { badgeOutline(tint: tint) }
                // La jauge dit déjà la zone.
                .accessibilityHidden(true)
        }
    }

    /// Une capsule sur une ligne ; un rectangle arrondi quand le nom de la zone passe à la ligne.
    @ViewBuilder
    private func badgeOutline(tint: Color) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny).strokeBorder(tint.opacity(0.4), lineWidth: 1)
        } else {
            Capsule().strokeBorder(tint.opacity(0.4), lineWidth: 1)
        }
    }

    /// « Ratio aigu / chronique 1,12. Tu peux maintenir ce rythme cette semaine. », le ratio en évidence.
    private func sentence(valueText: String, advice: String) -> AttributedString {
        var text = AttributedString(String(localized: "Ratio aigu / chronique \(valueText). \(advice)", bundle: .module))
        if let range = text.range(of: valueText) {
            text[range].font = .footnote.weight(.bold).monospacedDigit()
            text[range].foregroundColor = PulsePalette.text
        }
        return text
    }

    private static func tint(for zone: ACWRZone) -> Color {
        switch zone {
        case .undertraining: PulsePalette.run
        case .optimal: PulsePalette.ok
        case .elevated: PulsePalette.warn
        case .risk: PulsePalette.bad
        }
    }
}

#Preview("Charge, ratio 1,12") {
    LoadCard(content: .ratio(value: 1.12, valueText: "1,12", zoneTitle: "Zone optimale",
                             advice: "Tu peux maintenir ce rythme cette semaine."))
        .padding()
        .background(PulsePalette.background)
}

#Preview("Charge, cachée") {
    LoadCard(content: .hidden)
        .padding()
        .background(PulsePalette.background)
}

#Preview("Charge, accessibilité 3") {
    LoadCard(content: .ratio(value: 1.7, valueText: "1,7", zoneTitle: "Risque de blessure",
                             advice: "Ta charge a bondi : allège les prochains jours."))
        .padding()
        .background(PulsePalette.background)
        .dynamicTypeSize(.accessibility3)
}
