import SwiftUI

/// The training load bar (7 d / 28 d ratio), as a row of dots (`LoadGaugeBar`, the same as in the widgets): hollow when
/// under-loaded, filled and white in the optimal zone, gray in caution, the signal color in risk. A ring marks the ratio
/// and the dots already passed light up. The labels name the zones, color does not carry the meaning alone.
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

    // MARK: Labels

    /// In a row as long as the three labels fit, stacked at large text sizes.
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
