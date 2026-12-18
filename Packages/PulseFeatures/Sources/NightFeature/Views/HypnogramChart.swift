import Charts
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// L'hypnogramme : une rangée libellée par phase, un bloc par segment au motif de sa phase (`SleepStage.inkPattern` :
/// plein, trame, hachures, contour), de l'endormissement au réveil. Aucune couleur. Un trou sans donnée reste vide.
/// Les autres blocs comptés dans la nuit (une sieste) sont listés dessous.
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

    /// Les rangées de haut en bas (voir `NightText.hypnogramRows`) : chaque segment va dans la rangée de sa phase.
    private var rows: [SleepStage] {
        NightText.hypnogramRows(night)
    }

    private func name(of stage: SleepStage) -> String {
        NightText.stageName(stage, hasStages: night.hasStages)
    }

    var body: some View {
        // Les noms des rangées sont une colonne à part, centrée sur chaque bande : l'axe Y de Swift Charts les posait sur
        // la limite haute de la bande et par-dessus les blocs.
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
            // Plafonnée : aux tailles d'accessibilité, la colonne des noms mangerait la largeur du graphique. VoiceOver lit le
            // graphique, pas cette colonne.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityHidden(true)
            chart
        }
    }

    private var chart: some View {
        let stageLabel = String(localized: "Phase", bundle: .module)
        let timeLabel = String(localized: "Heure", bundle: .module)
        // Un segment dont la rangée n'est pas affichée (quelques secondes sans phase) n'est pas dessiné.
        let segments = night.segments.filter { rows.contains($0.stage) }
        return Chart(segments.indices, id: \.self) { index in
            RectangleMark(xStart: .value(timeLabel, segments[index].start), xEnd: .value(timeLabel, segments[index].end),
                          y: .value(stageLabel, name(of: segments[index].stage)))
                // La marque ne se voit pas : elle pose les axes et l'échelle. Le motif est dessiné par-dessus, d'un seul tracé.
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
        // La zone de tracé fait exactement une rangée par phase, pour tomber en face de la colonne des noms.
        .chartPlotStyle { plot in plot.frame(height: CGFloat(rows.count) * rowHeight) }
        .environment(\.locale, PulseLocale.current)
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NightText.spokenSummary(night, calendar: calendar))
        .accessibilityChartDescriptor(NightChartDescriptor.hypnogram(night, calendar: calendar))
    }
}

/// Les blocs de l'hypnogramme, dessinés d'un seul `Canvas` sur la zone de tracé : chaque segment dans la bande de sa phase,
/// rempli de son motif à l'encre.
private struct HypnogramBlocks: View {
    let segments: [SleepSegment]
    let rows: [SleepStage]
    let plot: CGRect
    /// L'abscisse d'une date dans la zone de tracé.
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
