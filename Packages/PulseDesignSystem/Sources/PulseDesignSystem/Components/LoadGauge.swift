import SwiftUI

/// La barre de charge d'entraînement (ratio 7 j / 28 j), en rangée de points (`LoadGaugeBar`, la même que dans les widgets) :
/// creux en sous-charge, pleins et blancs dans la zone optimale, gris en vigilance, du signal dans le risque. Un anneau marque le
/// ratio et les points déjà parcourus s'allument. Les libellés nomment les zones, la couleur ne porte pas seule le sens.
public struct LoadGauge: View {
    private let ratio: Double
    private let accessibilityLabel: String
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11.5

    public init(ratio: Double, accessibilityLabel: String) {
        self.ratio = ratio
        self.accessibilityLabel = accessibilityLabel
    }

    public var body: some View {
        VStack(spacing: 8) {
            LoadGaugeBar(ratio: ratio)
            labels
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: Libellés

    /// En ligne tant que les trois libellés tiennent, empilés aux grandes tailles de texte.
    private var labels: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label(Self.underTrainingLabel)
                Spacer(minLength: 0)
                label(Self.optimalLabel)
                Spacer(minLength: 0)
                label(Self.riskLabel)
            }
            VStack(alignment: .leading, spacing: 4) {
                label(Self.underTrainingLabel)
                label(Self.optimalLabel)
                label(Self.riskLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: labelSize))
            .foregroundStyle(PulsePalette.muted)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private static var underTrainingLabel: String { String(localized: "Sous-entraînement", bundle: .module) }
    private static var optimalLabel: String { String(localized: "0,8 à 1,3", bundle: .module) }
    private static var riskLabel: String { String(localized: "Risque", bundle: .module) }
}

#Preview("Jauge de charge") {
    VStack(spacing: 28) {
        LoadGauge(ratio: 0.6, accessibilityLabel: "Charge 0,6 : sous-entraînement")
        LoadGauge(ratio: 1.12, accessibilityLabel: "Charge 1,12 : zone optimale")
        LoadGauge(ratio: 1.7, accessibilityLabel: "Charge 1,7 : risque")
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(PulsePalette.background)
}
