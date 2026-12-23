import PulseDesignSystem
import PulseRecoveryEngine
import SwiftUI

/// « Charge d'entraînement »: the acute / chronic ratio zone as a pill, the gauge and the advice. While the history
/// does not cover 28 days, a text explains when the gauge will appear instead.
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

    /// The title and the zone pill; the pill moves under the title when the text grows.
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
                // The gauge already says the zone.
                .accessibilityHidden(true)
        }
    }

    /// A capsule on one line; a rounded rectangle when the zone name wraps.
    @ViewBuilder
    private func badgeOutline(tint: Color) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny).strokeBorder(tint.opacity(0.4), lineWidth: 1)
        } else {
            Capsule().strokeBorder(tint.opacity(0.4), lineWidth: 1)
        }
    }

    /// « Ratio aigu / chronique 1,12. Tu peux maintenir ce rythme cette semaine. », with the ratio highlighted.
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
