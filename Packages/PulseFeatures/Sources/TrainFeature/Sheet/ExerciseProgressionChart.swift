import Charts
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The curve of the best estimated 1RM of each session, extended with dotted lines by the projected trend (issue #150). A
/// summary sentence stands in as the VoiceOver label; the descriptor gives the audio graph and the point-by-point detail.
/// The projection is silent: the « Rythme actuel » line states it under the curve.
/// Values are plotted in the displayed unit (kilos or pounds).
struct ExerciseProgressionChart: View {
    let points: [ChartPoint]
    var projection: [ChartPoint] = []
    let summary: String
    let descriptor: PulseChartDescriptor
    /// A point's date and value spoken in words: « 26 octobre », « 80 kilos ».
    let spokenPoint: (ChartPoint) -> (label: String, value: String)
    @Environment(\.pulseTheme) private var theme

    private func displayed(_ point: ChartPoint) -> Double {
        PulseUnits.current.displayedWeight(kilograms: point.value)
    }

    var body: some View {
        let accent = Color(PulsePalette.accent(for: theme).accent)
        let dateName = String(localized: "Date", bundle: .module)
        let valueName = String(localized: "Maximum estimé en \(PulseSpoken.weightUnitName())", bundle: .module)
        let seriesName = String(localized: "Courbe", bundle: .module)
        let history = String(localized: "Séances", bundle: .module)
        let trend = String(localized: "Tendance", bundle: .module)
        Chart {
            ForEach(points) { point in
                let spoken = spokenPoint(point)
                // The line is decorative: only the point is read, once, with its date and value.
                LineMark(x: .value(dateName, point.date), y: .value(valueName, displayed(point)), series: .value(seriesName, history))
                    .foregroundStyle(accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                    .accessibilityHidden(true)
                PointMark(x: .value(dateName, point.date), y: .value(valueName, displayed(point)))
                    .foregroundStyle(accent)
                    .symbolSize(40)
                    .accessibilityLabel(spoken.label)
                    .accessibilityValue(spoken.value)
            }
            ForEach(projection) { point in
                LineMark(x: .value(dateName, point.date), y: .value(valueName, displayed(point)), series: .value(seriesName, trend))
                    .foregroundStyle(accent.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 5]))
                    .accessibilityHidden(true)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4])).foregroundStyle(PulsePalette.line)
                AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(PulsePalette.muted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 4])).foregroundStyle(PulsePalette.line)
                AxisValueLabel().foregroundStyle(PulsePalette.muted)
            }
        }
        .environment(\.locale, PulseLocale.current)
        .frame(height: 170)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary)
        .accessibilityChartDescriptor(descriptor)
    }
}
