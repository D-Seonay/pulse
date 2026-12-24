import Charts
import Foundation
import PulseDesignSystem
import PulseServices
import SwiftUI

/// The stacked bars strength / run / bike, each with its own ink pattern (solid, dot halftone, hatching): per day over 7 days,
/// per week beyond. The axis is not bounded to the period: the first week bar covers its whole week (see `LoadStats.bars`).
struct LoadBarsCard: View {
    let bars: [LoadBar]
    /// The totals of the period alone: the first bar may cover days from before the period.
    let totals: LoadTotals
    let window: StatsWindow
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 170

    /// What the load is worth, which has no unit: the minutes of a session multiplied by its rated effort (RPE), otherwise
    /// estimated, otherwise 6; capped at 5 for cycling (`TrainingLoad.loadSession`).
    static var formula: String {
        String(localized: "Charge = minutes × effort ressenti (de 1 à 10, estimé s'il n'est pas noté).", bundle: .module)
    }

    var body: some View {
        StatsChartCard(title: StatsText.loadTitle(window.period.loadBucket)) {
            if totals.totalLoad > 0 {
                chart
                StatsLegend(patterns: LoadBarLayers.legend(of: bars).map { ($0.name, $0.pattern) })
                StatsNote(text: Self.formula)
            } else {
                StatsEmptyNote(reason: String(localized: "aucune séance chronométrée sur la période", bundle: .module))
            }
        }
    }

    private var chart: some View {
        let bucket = window.period.loadBucket
        let unit = window.unit(of: bucket)
        let startLabel = String(localized: "Début", bundle: .module)
        let loadLabel = String(localized: "Charge", bundle: .module)
        return Chart(bars) { bar in
            // All the slices, even at zero: the axis keeps its extent. A slice at zero is silent for VoiceOver.
            ForEach(LoadBarLayers.marks(of: bar)) { layer in
                let spoken = StatsText.loadBarSpoken(start: bar.start, discipline: layer.discipline.name,
                                                     value: layer.end - layer.start, bucket: bucket, calendar: window.calendar)
                // The mark is not visible: it carries the scale, touch reading and VoiceOver. The patterns are drawn
                // on top, in a single pass (`LoadBarPatterns`), like the sleep bars.
                BarMark(x: .value(startLabel, bar.start, unit: unit), yStart: .value(loadLabel, layer.start),
                        yEnd: .value(loadLabel, layer.end), width: .ratio(LoadBarPatterns.widthRatio))
                    .foregroundStyle(.clear)
                    .accessibilityHidden(layer.end == layer.start)
                    .accessibilityLabel(spoken.label)
                    .accessibilityValue(spoken.value)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    LoadBarPatterns(bars: bars, unit: unit, calendar: window.calendar, plot: geometry[anchor], proxy: proxy)
                }
            }
        }
        .chartLegend(.hidden)
        .statsAxes(calendar: window.calendar)
        .statsChartSelection { StatsChartReadings.load(bars, at: $0, bucket: bucket, calendar: window.calendar) }
        .frame(height: chartHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(StatsText.loadSummary(totals: totals, period: window.period))
        .accessibilityChartDescriptor(StatsChartDescriptors.load(bars: bars, totals: totals, window: window))
    }
}

/// The load bars, drawn in a single `Canvas` over the plot area: each slice with the pattern of its discipline, at the
/// exact place of its mark (same date unit, same share of the width).
private struct LoadBarPatterns: View {
    /// The share of the date unit that the bar occupies; the invisible mark takes the same.
    static let widthRatio = 0.7

    let bars: [LoadBar]
    let unit: Calendar.Component
    let calendar: Calendar
    let plot: CGRect
    let proxy: ChartProxy

    var body: some View {
        Canvas { context, _ in
            context.clip(to: Path(plot))
            for bar in bars {
                guard let interval = calendar.dateInterval(of: unit, for: bar.start),
                      let start = proxy.position(forX: interval.start), let end = proxy.position(forX: interval.end) else { continue }
                let width = (end - start) * Self.widthRatio
                let minX = plot.minX + (start + end) / 2 - width / 2
                for layer in LoadBarLayers.layers(of: bar) {
                    guard let bottom = proxy.position(forY: layer.start), let top = proxy.position(forY: layer.end) else { continue }
                    let rect = CGRect(x: minX, y: plot.minY + top, width: width, height: bottom - top)
                    layer.discipline.pattern.fill(rect, in: &context, cornerRadius: 0)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
