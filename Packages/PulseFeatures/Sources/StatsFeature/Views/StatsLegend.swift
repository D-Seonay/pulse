import PulseDesignSystem
import SwiftUI

/// The sample of a legend entry: what the chart actually draws for this series.
enum StatsLegendSample: Equatable {
    /// A square, at its ink level or its pattern: a bar, an area.
    case swatch(InkPattern)
    /// A short solid stroke: a curve.
    case line
    /// A short dashed stroke: a baseline.
    case dashedLine
    /// A dot: a scatter plot.
    case point
}

/// A legend entry with a stroke sample: its name, its sample and its ink level.
struct StatsLegendEntry {
    let label: String
    let sample: StatsLegendSample
    let style: Color
}

/// The legend of an ink chart: per series, a square at its ink level or its pattern, or the sample of the stroke (solid,
/// dashed) or of the point that the chart draws.
struct StatsLegend: View {
    private struct Item {
        let label: String
        let sample: StatsLegendSample
        let color: Color
    }

    private let items: [Item]

    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 10

    /// Series told apart by their ink level.
    init(items: [(label: String, style: Color)]) {
        self.items = items.map { Item(label: $0.label, sample: .swatch(.solid), color: $0.style) }
    }

    /// Series told apart by their pattern (`InkPattern`).
    init(patterns: [(label: String, pattern: InkPattern)]) {
        self.items = patterns.map { Item(label: $0.label, sample: .swatch($0.pattern), color: PulsePalette.ink) }
    }

    /// Series told apart by their stroke: curve, dashed baseline, points.
    init(samples: [StatsLegendEntry]) {
        self.items = samples.map { Item(label: $0.label, sample: $0.sample, color: $0.style) }
    }

    var body: some View {
        // The entries fit on one line, otherwise one under the other: none overflows.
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
    /// The width of a stroke sample, in legend squares: enough for two and a half dashes.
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

/// The strokes of the curves with a baseline, shared by the chart and its legend: the sample is the stroke that is drawn.
enum StatsStroke {
    static var curve: StrokeStyle { StrokeStyle(lineWidth: 2, lineJoin: .round) }
    static var baseline: StrokeStyle { StrokeStyle(lineWidth: 1.5, dash: [4, 4]) }
}
