import Charts
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// La courbe du meilleur 1RM estimé de chaque séance, prolongée en pointillés par la tendance projetée (issue #150). Une phrase
/// de résumé tient lieu d'étiquette VoiceOver ; le descripteur donne le graphique audio et le détail point par point. La
/// projection est muette : la ligne « Rythme actuel » la dit sous la courbe.
/// Les valeurs sont tracées dans l'unité affichée (kilos ou livres).
struct ExerciseProgressionChart: View {
    let points: [ChartPoint]
    var projection: [ChartPoint] = []
    let summary: String
    let descriptor: PulseChartDescriptor
    /// La date et la valeur d'un point dites en mots : « 26 octobre », « 80 kilos ».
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
                // La ligne est décorative : seul le point est lu, une fois, avec sa date et sa valeur.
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
        .environment(\.locale, Locale(identifier: "fr_FR"))
        .frame(height: 170)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary)
        .accessibilityChartDescriptor(descriptor)
    }
}
