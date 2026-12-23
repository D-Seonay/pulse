import Charts
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The hypnogram: one labeled row per stage, one block per segment in the pattern of its stage (`SleepStage.inkPattern`:
/// solid, halftone, hatching, outline), from falling asleep to waking. No color. A gap with no data stays empty.
/// The other blocks counted in the night (a nap) are listed below.
struct HypnogramCard: View {
    let night: NightSleep
    let calendar: Calendar

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(String(localized: "Phases de la nuit", bundle: .module))
                    .pulseEyebrow(PulsePalette.text2)
                    .accessibilityAddTraits(.isHeader)
                HypnogramChart(night: night, calendar: calendar)
                ForEach(night.otherBlocks.indices, id: \.self) { index in
                    Text(NightText.otherBlock(night.otherBlocks[index], calendar: calendar))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct HypnogramChart: View {
    let night: NightSleep
    let calendar: Calendar
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 40

    /// The rows from top to bottom (see `NightText.hypnogramRows`): each segment goes in the row of its stage.
    private var rows: [SleepStage] {
        NightText.hypnogramRows(night)
    }

    private func name(of stage: SleepStage) -> String {
        NightText.stageName(stage, hasStages: night.hasStages)
    }

    var body: some View {
        // The row names are a separate column, centered on each band: the Swift Charts Y axis put them on
        // the top edge of the band and over the blocks.
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows, id: \.self) { stage in
                    Text(name(of: stage))
                        .font(.caption)
                        .foregroundStyle(PulsePalette.text2)
                        .lineLimit(1)
                        .frame(height: rowHeight)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            // Capped: at accessibility sizes, the name column would eat the width of the chart. VoiceOver reads the
            // chart, not this column.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityHidden(true)
            chart
        }
    }

    private var chart: some View {
        let stageLabel = String(localized: "Phase", bundle: .module)
        let timeLabel = String(localized: "Heure", bundle: .module)
        // A segment whose row is not shown (a few seconds with no stage) is not drawn.
        let segments = night.segments.filter { rows.contains($0.stage) }
        return Chart(segments.indices, id: \.self) { index in
            RectangleMark(xStart: .value(timeLabel, segments[index].start), xEnd: .value(timeLabel, segments[index].end),
                          y: .value(stageLabel, name(of: segments[index].stage)))
                // The mark is not visible: it sets the axes and the scale. The pattern is drawn on top, in a single pass.
                .foregroundStyle(.clear)
                .accessibilityHidden(true)
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    HypnogramBlocks(segments: segments, rows: rows, plot: geometry[anchor]) { proxy.position(forX: $0) }
                }
            }
        }
        .chartYScale(domain: rows.map(name(of:)))
        .chartXScale(domain: night.fellAsleep...max(night.wokeUp, night.fellAsleep.addingTimeInterval(60)))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4])).foregroundStyle(PulsePalette.line)
                AxisValueLabel(format: .dateTime.hour().minute()).foregroundStyle(PulsePalette.muted)
            }
        }
        .chartYAxis(.hidden)
        // The plot area is exactly one row per stage, to line up with the name column.
        .chartPlotStyle { plot in plot.frame(height: CGFloat(rows.count) * rowHeight) }
        .environment(\.locale, PulseLocale.current)
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NightText.spokenSummary(night, calendar: calendar))
        .accessibilityChartDescriptor(NightChartDescriptor.hypnogram(night, calendar: calendar))
    }
}

/// The hypnogram blocks, drawn in a single `Canvas` over the plot area: each segment in the band of its stage,
/// filled with its ink pattern.
private struct HypnogramBlocks: View {
    let segments: [SleepSegment]
    let rows: [SleepStage]
    let plot: CGRect
    /// The x position of a date in the plot area.
    let position: (Date) -> CGFloat?

    var body: some View {
        Canvas { context, _ in
            guard !rows.isEmpty else { return }
            let band = plot.height / CGFloat(rows.count)
            for segment in segments {
                guard let row = rows.firstIndex(of: segment.stage), let start = position(segment.start),
                      let end = position(segment.end) else { continue }
                let rect = CGRect(x: plot.minX + start, y: plot.minY + CGFloat(row) * band + band * 0.15,
                                  width: max(end - start, 1), height: band * 0.7)
                segment.stage.inkPattern.fill(rect, in: &context)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
