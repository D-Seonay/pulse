import PulseDesignSystem
import SwiftUI

/// L'échantillon d'une entrée de légende : ce que le graphique dessine vraiment pour cette série.
enum StatsLegendSample: Equatable {
    /// Un carré, à son niveau d'encre ou à son motif : une barre, une surface.
    case swatch(InkPattern)
    /// Un court trait plein : une courbe.
    case line
    /// Un court trait pointillé : une ligne de base.
    case dashedLine
    /// Un point : un nuage de points.
    case point
}

/// Une entrée de légende à échantillon de tracé : son nom, son échantillon et son niveau d'encre.
struct StatsLegendEntry {
    let label: String
    let sample: StatsLegendSample
    let style: Color
}

/// La légende d'un graphique en encre : par série, un carré à son niveau d'encre ou à son motif, ou l'échantillon du trait
/// (plein, pointillé) ou du point que le graphique dessine.
struct StatsLegend: View {
    private struct Item {
        let label: String
        let sample: StatsLegendSample
        let color: Color
    }

    private let items: [Item]

    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 10

    /// Des séries qui se distinguent par leur niveau d'encre.
    init(items: [(label: String, style: Color)]) {
        self.items = items.map { Item(label: $0.label, sample: .swatch(.solid), color: $0.style) }
    }

    /// Des séries qui se distinguent par leur motif (`InkPattern`).
    init(patterns: [(label: String, pattern: InkPattern)]) {
        self.items = patterns.map { Item(label: $0.label, sample: .swatch($0.pattern), color: PulsePalette.ink) }
    }

    /// Des séries qui se distinguent par leur tracé : courbe, ligne de base en pointillés, points.
    init(samples: [StatsLegendEntry]) {
        self.items = samples.map { Item(label: $0.label, sample: $0.sample, color: $0.style) }
    }

    var body: some View {
        // Les entrées tiennent sur une ligne, sinon l'une sous l'autre : aucune ne déborde.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { entries }
            VStack(alignment: .leading, spacing: 6) { entries }
        }
        .accessibilityHidden(true)
    }

    private var entries: some View {
        ForEach(items.indices, id: \.self) { index in
            HStack(spacing: 6) {
                sample(items[index])
                Text(items[index].label)
                    .font(.caption)
                    .foregroundStyle(PulsePalette.text2)
            }
        }
    }
}

extension StatsLegend {
    /// La largeur d'un échantillon de trait, en carrés de légende : assez pour deux tirets et demi.
    private static let lineWidthRatio: CGFloat = 2.2

    @ViewBuilder
    private func sample(_ item: Item) -> some View {
        switch item.sample {
        case let .swatch(pattern):
            InkPatternFill(pattern, color: item.color, cornerRadius: 2).frame(width: swatch, height: swatch)
        case .line:
            stroke(StatsStroke.curve, color: item.color)
        case .dashedLine:
            stroke(StatsStroke.baseline, color: item.color)
        case .point:
            Circle().fill(item.color).frame(width: swatch * 0.6, height: swatch * 0.6).frame(width: swatch, height: swatch)
        }
    }

    private func stroke(_ style: StrokeStyle, color: Color) -> some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height / 2))
            path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(path, with: .color(color), style: style)
        }
        .frame(width: swatch * Self.lineWidthRatio, height: swatch)
    }
}

/// Les traits des courbes à ligne de base, partagés par le graphique et sa légende : l'échantillon est le trait dessiné.
enum StatsStroke {
    static var curve: StrokeStyle { StrokeStyle(lineWidth: 2, lineJoin: .round) }
    static var baseline: StrokeStyle { StrokeStyle(lineWidth: 1.5, dash: [4, 4]) }
}
