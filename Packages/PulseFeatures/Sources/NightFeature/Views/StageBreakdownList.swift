import PulseDesignSystem
import PulseDomain
import SwiftUI

/// La répartition par phase : une seule barre partagée entre les phases (profond, léger, paradoxal, éveil, puis sans phase),
/// chacune à son motif, et une légende d'une ligne par phase : le motif, le nom, la durée et la part de la nuit, alignées à
/// droite ; l'écart à la moyenne des 14 nuits précédentes sous le nom. Chaque ligne se lit en une phrase.
struct StageBreakdownList: View {
    let rows: [BreakdownRow]
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var swatch: CGFloat = 14
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(String(localized: "Répartition", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                    .accessibilityAddTraits(.isHeader)
                InkPatternBar(slices: rows.map { InkPatternSlice(pattern: $0.stage.inkPattern, weight: Double($0.minutes)) })
                    .frame(height: barHeight)
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(rows) { row in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    swatch(of: row)
                                    name(of: row)
                                }
                                Text("\(PulseFormat.duration(minutes: row.minutes)) · \(NightText.share(row.share))")
                                    .font(PulseFont.value(.subheadline))
                                    .foregroundStyle(PulsePalette.text2)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Self.spoken(row))
                        }
                    }
                } else {
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(rows) { row in
                            GridRow {
                                swatch(of: row)
                                name(of: row)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(PulseFormat.duration(minutes: row.minutes))
                                    .font(PulseFont.value(.subheadline))
                                    .foregroundStyle(PulsePalette.text)
                                    .gridColumnAlignment(.trailing)
                                Text(NightText.share(row.share))
                                    .font(PulseFont.value(.subheadline, weight: .regular))
                                    .foregroundStyle(PulsePalette.text2)
                                    .gridColumnAlignment(.trailing)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Self.spoken(row))
                        }
                    }
                }
            }
        }
    }

    /// La pastille au motif de la phase, posée sur la ligne de base du nom.
    private func swatch(of row: BreakdownRow) -> some View {
        InkPatternFill(row.stage.inkPattern)
            .frame(width: swatch, height: swatch)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - swatch * 0.14 }
    }

    private func name(of row: BreakdownRow) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(row.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            if let delta = row.delta {
                Text(String(localized: "\(delta) par rapport à ta moyenne", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.muted)
            }
        }
    }

    /// « Profond, 1 heure 30 minutes, 20 %, 12 minutes de plus que ta moyenne ».
    static func spoken(_ row: BreakdownRow) -> String {
        var text = "\(row.name), \(NightText.spokenMinutes(row.minutes)), \(NightText.share(row.share))"
        if let delta = row.delta {
            text += String(localized: ", \(delta) par rapport à ta moyenne", bundle: .module)
        }
        return text
    }
}
