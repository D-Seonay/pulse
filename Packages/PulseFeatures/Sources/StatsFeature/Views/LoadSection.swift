import Charts
import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// La vue Charge (spec M7 §6) : aiguë (« 7 derniers jours »), chronique (« Moyenne sur 28 jours ») et ratio du jour, la courbe
/// du ratio et son bilan, la charge par discipline, puis les totaux de la période. Comme dans toutes les vues de Stats, une
/// tuile sans valeur reste à sa place et dit pourquoi (`StatsEmptyNote`) : avant 28 jours d'historique, combien il en manque.
struct LoadSection: View {
    let load: LoadStats
    let window: StatsWindow

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            // Les trois chiffres du jour sur une seule ligne, leurs titres sur deux lignes au plus.
            StatsTileGrid(tiles: tiles, columns: 3, compactTitleLines: 2)
            StatsNote(text: String(localized: "Ratio aigu / chronique = 7 derniers jours ÷ moyenne sur 28 jours.", bundle: .module))
            LoadRatioCard(load: load, window: window)
            LoadBarsCard(bars: load.bars, totals: load.totals, window: window)
            LoadTotalsCard(totals: load.totals)
        }
    }

    private var tiles: [StatsTileContent] {
        let today = load.today
        let reason = Self.missingRatioReason(daysUntilRatio: load.daysUntilRatio)
        var acuteDetails: [String] = []
        var acuteSpoken: [String] = []
        if let today, let before = load.acuteWeekBefore,
           let change = StatsText.change(StatsComparison(value: today.acute, previous: before)) {
            acuteDetails.append(String(localized: "\(change) vs sem. passée", bundle: .module))
            acuteSpoken.append(String(localized: "\(change) par rapport à la semaine passée", bundle: .module))
        }
        return [
            // La charge aiguë : la somme des 7 derniers jours, aujourd'hui compris.
            StatsTileContent(title: String(localized: "7 derniers jours", bundle: .module),
                             value: today.map { StatsText.number($0.acute) }, details: acuteDetails, emptyReason: reason,
                             spokenTitle: String(localized: "Charge des 7 derniers jours", bundle: .module), spokenDetails: acuteSpoken),
            // La charge chronique : la somme des 28 derniers jours divisée par 4, une semaine moyenne.
            StatsTileContent(title: String(localized: "Moyenne sur 28 jours", bundle: .module),
                             value: today.map { StatsText.number($0.chronic) },
                             details: [String(localized: "par semaine", bundle: .module)], emptyReason: reason,
                             spokenTitle: String(localized: "Charge moyenne sur 28 jours", bundle: .module)),
            StatsTileContent(title: String(localized: "Ratio", bundle: .module),
                             value: today.map { PulseFormat.decimal($0.ratio, maxFractionDigits: 2) },
                             details: today.map { [Self.zoneTitle($0.zone)] } ?? [], emptyReason: reason,
                             spokenTitle: String(localized: "Ratio aigu sur chronique", bundle: .module))
        ]
    }

    /// Pourquoi le ratio du jour manque : l'historique est trop court, ou ses 28 jours n'ont aucune charge.
    static func missingRatioReason(daysUntilRatio: Int?) -> String {
        guard let days = daysUntilRatio else {
            return String(localized: "aucune séance chronométrée sur les 28 derniers jours", bundle: .module)
        }
        return days == 1
            ? String(localized: "28 jours d'historique nécessaires, encore 1 jour", bundle: .module)
            : String(localized: "28 jours d'historique nécessaires, encore \(days) jours", bundle: .module)
    }

    /// La phrase de la carte du ratio avant 28 jours d'historique, à la place de la courbe.
    static func ratioWaitingText(days: Int) -> String {
        days == 1
            ? String(localized: "Le ratio aigu / chronique s'affiche après 28 jours d'historique (encore 1 jour)", bundle: .module)
            : String(localized: "Le ratio aigu / chronique s'affiche après 28 jours d'historique (encore \(days) jours)",
                     bundle: .module)
    }

    static func zoneTitle(_ zone: ACWRZone) -> String {
        switch zone {
        case .undertraining: String(localized: "Sous-entraînement", bundle: .module)
        case .optimal: String(localized: "Zone optimale", bundle: .module)
        case .elevated: String(localized: "Charge élevée", bundle: .module)
        case .risk: String(localized: "Risque de blessure", bundle: .module)
        }
    }

    /// La phrase de bilan sous la courbe : factuelle, sans conseil.
    static func sentence(for verdict: LoadVerdict, calendar: Calendar) -> String {
        switch verdict {
        case .deload(let until):
            let date = StatsText.dayMonth(until, calendar: calendar)
            return String(localized: "Décharge en cours jusqu'au \(date)", bundle: .module)
        case .optimal(let weeks):
            return weeks == 1
                ? String(localized: "Dans la zone optimale depuis 1 semaine", bundle: .module)
                : String(localized: "Dans la zone optimale depuis \(weeks) semaines", bundle: .module)
        case .elevated(let days):
            return days == 1
                ? String(localized: "Au-dessus de 1,3 depuis 1 jour", bundle: .module)
                : String(localized: "Au-dessus de 1,3 depuis \(days) jours", bundle: .module)
        case .low:
            return String(localized: "Sous 0,8 : charge en baisse", bundle: .module)
        case .steady:
            return String(localized: "Dans la zone optimale", bundle: .module)
        }
    }
}

// MARK: - Courbe du ratio

/// La courbe du ratio, la bande optimale 0,8 – 1,3 et la ligne de risque à 1,5, seule touche de couleur ; avant 28 jours
/// d'historique, une phrase à la place. Le ratio du jour est dans sa tuile, pas répété ici.
private struct LoadRatioCard: View {
    let load: LoadStats
    let window: StatsWindow
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 170

    var body: some View {
        StatsChartCard(title: String(localized: "Ratio aigu / chronique", bundle: .module),
                       spokenTitle: String(localized: "Ratio aigu sur chronique", bundle: .module)) {
            if let days = load.daysUntilRatio {
                Text(LoadSection.ratioWaitingText(days: days))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            } else if load.ratioPoints.isEmpty {
                // Un jour n'a pas de point quand les 28 jours qui finissent ce jour-là n'ont aucune charge.
                StatsEmptyNote(reason: String(localized: "aucune séance chronométrée sur la période ni sur les 28 jours d'avant",
                                              bundle: .module))
            } else {
                chart
            }
            if let verdict = load.verdict {
                Text(LoadSection.sentence(for: verdict, calendar: window.calendar))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var chart: some View {
        let points = load.ratioPoints
        let top = StatsChartDescriptors.ratioTop(points)
        let dayName = String(localized: "Jour", bundle: .module)
        let ratioName = String(localized: "Ratio", bundle: .module)
        return Chart {
            // Les décorations (bande, ligne de risque, courbe) sont tues : le résumé et le descripteur disent tout, et le point du
            // jour est lu une fois, avec sa date.
            RectangleMark(yStart: .value(String(localized: "Bas de la zone optimale", bundle: .module), 0.8),
                          yEnd: .value(String(localized: "Haut de la zone optimale", bundle: .module), 1.3))
                .foregroundStyle(StatsInk.zone)
                .accessibilityHidden(true)
            // Le fond pâle ne se voit pas seul (1,15:1) : ses deux bords sont tracés à 3:1 et la zone est nommée, comme le risque.
            ForEach([0.8, 1.3], id: \.self) { edge in
                RuleMark(y: .value(String(localized: "Zone optimale", bundle: .module), edge))
                    .foregroundStyle(StatsInk.light)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .annotation(position: .top, alignment: .trailing, spacing: PulseSpacing.xxs) {
                        if edge == 1.3 {
                            Text(String(localized: "0,8–1,3 optimal", bundle: .module))
                                .pulseEyebrow(PulsePalette.text2)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityHidden(true)
            }
            RuleMark(y: .value(String(localized: "Risque", bundle: .module), 1.5))
                .foregroundStyle(PulsePalette.signal)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                .annotation(position: .top, alignment: .leading, spacing: PulseSpacing.xxs) {
                    Text(String(localized: "1,5 risque", bundle: .module))
                        .pulseEyebrow(PulsePalette.signal)
                        .accessibilityHidden(true)
                }
                .accessibilityHidden(true)
            ForEach(points) { point in
                LineMark(x: .value(dayName, point.date), y: .value(ratioName, point.value))
                    .foregroundStyle(StatsInk.full)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                    .accessibilityHidden(true)
            }
            if let last = points.last {
                let spoken = StatsText.ratioPointSpoken(last, calendar: window.calendar)
                PointMark(x: .value(dayName, last.date), y: .value(ratioName, last.value))
                    .foregroundStyle(StatsInk.full)
                    .symbolSize(36)
                    .accessibilityLabel(spoken.label)
                    .accessibilityValue(spoken.value)
            }
        }
        .statsPinnedDomain(window)
        .chartYScale(domain: 0...top)
        .statsAxes(calendar: window.calendar)
        .statsChartSelection { StatsChartReadings.ratio(points, at: $0, calendar: window.calendar) }
        .frame(height: chartHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(StatsText.ratioSummary(points: points, period: window.period))
        .accessibilityChartDescriptor(StatsChartDescriptors.ratio(points: points, window: window))
    }
}

// MARK: - Totaux

/// Les totaux de la période ; une ligne sans donnée (aucune course, aucun tonnage) n'apparaît pas plutôt que d'afficher 0.
private struct LoadTotalsCard: View {
    let totals: LoadTotals
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct Row {
        let label: String
        let value: String
        let spoken: String
    }

    var body: some View {
        StatsChartCard(title: String(localized: "Totaux de la période", bundle: .module)) {
            if totals.sessions == 0 {
                StatsEmptyNote(reason: String(localized: "aucune séance sur la période", bundle: .module))
            } else {
                if dynamicTypeSize.isAccessibilitySize {
                    // Une ligne par total : l'étiquette, puis la valeur dessous, à pleine largeur.
                    VStack(alignment: .leading, spacing: PulseSpacing.md) {
                        ForEach(rows, id: \.label) { row in
                            VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                                Text(row.label).pulseEyebrow()
                                valueText(row)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(row.label)
                            .accessibilityValue(row.spoken)
                        }
                    }
                } else {
                    Grid(alignment: .leading, horizontalSpacing: PulseSpacing.lg, verticalSpacing: 10) {
                        ForEach(rows, id: \.label) { row in
                            // Un seul élément par ligne : la cellule de gauche est tue, celle de droite dit l'étiquette et la valeur.
                            GridRow {
                                // L'étiquette prend la largeur qui reste : les valeurs s'alignent au bord droit de la carte.
                                Text(row.label).pulseEyebrow().accessibilityHidden(true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                valueText(row)
                                    .gridColumnAlignment(.trailing)
                                    .accessibilityLabel(row.label)
                                    .accessibilityValue(row.spoken)
                            }
                        }
                    }
                }
                if let share = totals.strengthShare {
                    ShareBar(strengthShare: share)
                }
            }
        }
    }

    private func valueText(_ row: Row) -> some View {
        Text(row.value)
            .font(PulseFont.value(.body))
            .foregroundStyle(PulsePalette.text)
    }

    private var rows: [Row] {
        // Musculation, course et vélo, abandons compris : la vue Séances, elle, ne compte que la musculation terminée.
        var rows = [Row(label: String(localized: "Séances, tous sports", bundle: .module), value: "\(totals.sessions)",
                        spoken: "\(totals.sessions)")]
        if totals.minutes > 0 {
            rows.append(Row(label: String(localized: "Durée totale", bundle: .module),
                            value: StatsText.duration(minutes: totals.minutes),
                            spoken: StatsText.durationSpoken(minutes: totals.minutes)))
        }
        if totals.tonnageKg > 0 {
            rows.append(Row(label: String(localized: "Tonnage", bundle: .module),
                            value: PulseUnits.current.weight(totals.tonnageKg, maxFractionDigits: 0, grouped: true),
                            spoken: PulseSpoken.kilos(totals.tonnageKg.rounded())))
        }
        if totals.runMeters > 0 {
            rows.append(Row(label: String(localized: "Distance courue", bundle: .module),
                            value: StatsText.kilometers(meters: totals.runMeters),
                            spoken: StatsText.kilometersSpoken(meters: totals.runMeters)))
        }
        if totals.rideMeters > 0 {
            rows.append(Row(label: String(localized: "Distance roulée", bundle: .module),
                            value: StatsText.kilometers(meters: totals.rideMeters),
                            spoken: StatsText.kilometersSpoken(meters: totals.rideMeters)))
        }
        return rows
    }
}

/// La répartition de la charge : musculation en encre pleine, endurance (course et vélo) en encre moyenne.
private struct ShareBar: View {
    let strengthShare: Double
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var barHeight: CGFloat = 6

    var body: some View {
        let strength = min(max(strengthShare, 0), 1)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PulseSpacing.xxs))
            : AnyLayout(HStackLayout())
        VStack(alignment: .leading, spacing: 6) {
            layout {
                Text(String(localized: "Musculation \(PulseFormat.integer(strength * 100, unit: "%"))", bundle: .module))
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                Text(String(localized: "Endurance \(PulseFormat.integer((1 - strength) * 100, unit: "%"))", bundle: .module))
            }
            .font(.caption)
            .foregroundStyle(PulsePalette.text2)
            GeometryReader { proxy in
                HStack(spacing: PulseSpacing.xxs) {
                    Capsule().fill(StatsInk.full).frame(width: proxy.size.width * strength)
                    Capsule().fill(StatsInk.medium)
                }
            }
            .frame(height: barHeight)
            .accessibilityHidden(true)
        }
        .padding(.top, PulseSpacing.xs)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Charge, 30 jours") {
    StatsSectionPreview(period: .month) { snapshot, window in LoadSection(load: snapshot.load, window: window) }
}

#Preview("Charge, 7 jours") {
    StatsSectionPreview(period: .week) { snapshot, window in LoadSection(load: snapshot.load, window: window) }
}

#Preview("Charge, 1 an") {
    StatsSectionPreview(period: .year) { snapshot, window in LoadSection(load: snapshot.load, window: window) }
}

#Preview("Charge, sans historique") {
    StatsSectionPreview(withHistory: false) { snapshot, window in LoadSection(load: snapshot.load, window: window) }
}

#Preview("Charge, accessibilité 3") {
    StatsSectionPreview(period: .month) { snapshot, window in LoadSection(load: snapshot.load, window: window) }
        .dynamicTypeSize(.accessibility3)
}
#endif
