import PulseDesignSystem
import SwiftUI

/// Le bloc du programme actif dans le Planning (#247) : la semaine et sa phase, une rangée d'une marque par semaine (pleines
/// les semaines passées, la semaine en cours plus grande, un anneau pour la décharge) et la décharge à venir.
struct BlockCard: View {
    let block: PlanningBlock

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "Bloc", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                    .accessibilityAddTraits(.isHeader)
                Text(block.title)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(block.titleSpoken)
                weeks
                if let detail = block.detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(PlanningIdentifiers.block)
    }

    /// Décoratif : le titre dit déjà la semaine.
    private var weeks: some View {
        HStack(spacing: 6) {
            ForEach(1...max(block.weeks, 1), id: \.self) { number in
                mark(number)
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func mark(_ number: Int) -> some View {
        let isDeload = number == block.weeks
        let isCurrent = number == block.current
        let isPast = number < block.current
        let size: CGFloat = isCurrent ? 14 : 9
        if isDeload && !isPast {
            Circle()
                .strokeBorder(isCurrent ? PulsePalette.ink : PulsePalette.text2, lineWidth: isCurrent ? 2.5 : 1.5)
                .frame(width: size, height: size)
        } else {
            Circle()
                .fill(isPast || isCurrent ? PulsePalette.ink : PulsePalette.text2.opacity(0.45))
                .frame(width: size, height: size)
        }
    }
}
