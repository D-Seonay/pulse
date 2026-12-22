import Charts
import Foundation
import PulseDesignSystem
import PulseServices
import SwiftUI

/// Les barres empilées musculation / course / vélo, chacune à son motif à l'encre (plein, trame de points, hachures) : par
/// jour sur 7 jours, par semaine au-delà. L'axe n'est pas borné à la période : la première barre de semaine couvre sa semaine
/// entière (voir `LoadStats.bars`).
struct LoadBarsCard: View {
    let bars: [LoadBar]
    /// Les totaux de la période seule : la première barre peut couvrir des jours d'avant la période.
    let totals: LoadTotals
    let window: StatsWindow
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 170

    /// Ce que vaut la charge, qui n'a pas d'unité : les minutes d'une séance multipliées par son effort (RPE) noté, sinon
    /// estimé, sinon 6 ; plafonné à 5 pour le vélo (`TrainingLoad.loadSession`).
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
            // Toutes les tranches, même à zéro : l'axe garde son étendue. Une tranche à zéro est tue à VoiceOver.
            ForEach(LoadBarLayers.marks(of: bar)) { layer in
                let spoken = StatsText.loadBarSpoken(start: bar.start, discipline: layer.discipline.name,
                                                     value: layer.end - layer.start, bucket: bucket, calendar: window.calendar)
                // La marque ne se voit pas : elle porte l'échelle, la lecture au doigt et VoiceOver. Les motifs sont dessinés
                // par-dessus, d'un seul tracé (`LoadBarPatterns`), comme les barres de sommeil.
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

/// Les barres de charge, dessinées d'un seul `Canvas` sur la zone de tracé : chaque tranche au motif de sa discipline, à la
/// place exacte de sa marque (même unité de date, même part de la largeur).
private struct LoadBarPatterns: View {
    /// La part de l'unité de date que la barre occupe ; la marque invisible prend la même.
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
