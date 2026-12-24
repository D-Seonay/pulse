import PulseDesignSystem
import SwiftUI

/// The block of the active program in Planning (#247): the week and its phase, a row with one mark per week (filled
/// for past weeks, the current week larger, a ring for the deload) and the upcoming deload.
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

    /// Decorative: the title already says the week.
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
                .fill(isPast || isCurrent ? PulsePalette.ink : PulsePalette.faint)
                .frame(width: size, height: size)
        }
    }
}
