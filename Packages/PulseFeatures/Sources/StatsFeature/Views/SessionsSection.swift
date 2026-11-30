import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La vue Séances (d'après Overload, `SPEC.md` §7.6) : RPE moyen, durée moyenne et objectifs atteints sur la période, puis les
/// zones de répétitions, les séries par type et les routines les plus faites. Les séances de musculation terminées seulement.
struct SessionsSection: View {
    let sessions: SessionStats
    let window: StatsWindow

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            StatsTileGrid(tiles: [rpeTile, durationTile, goalsTile])
            RepZonesCard(sessions: sessions)
            SetTypesCard(sessions: sessions)
            RoutinesCard(routines: sessions.routines)
        }
    }

    private static var noSession: String { String(localized: "aucune séance de musculation terminée sur la période", bundle: .module) }

    private var rpeTile: StatsTileContent {
        let days = window.period.days
        return StatsTileContent(
            title: String(localized: "RPE moyen", bundle: .module),
            value: sessions.averageRPE.map { PulseFormat.decimal($0.value, maxFractionDigits: 1) },
            details: sessions.averageRPE.map {
                [StatsText.rpeDelta($0, days: days, previousSessions: sessions.sessionsInPreviousPeriod)]
            } ?? [],
            emptyReason: sessions.sessionsInPeriod == 0
                ? Self.noSession : String(localized: "aucune série notée sur la période", bundle: .module),
            spokenTitle: String(localized: "Effort moyen ressenti", bundle: .module),
            spokenDetails: sessions.averageRPE.map {
                [StatsText.rpeDeltaSpoken($0, days: days, previousSessions: sessions.sessionsInPreviousPeriod)]
            })
    }

    private var durationTile: StatsTileContent {
        let days = window.period.days
        return StatsTileContent(
            title: String(localized: "Durée moyenne", bundle: .module),
            value: sessions.averageMinutes.map { StatsText.duration(minutes: $0.value) },
            details: sessions.averageMinutes.map { [StatsText.minutesDelta($0, days: days)] } ?? [],
            emptyReason: sessions.sessionsInPeriod == 0
                ? Self.noSession : String(localized: "aucune séance chronométrée sur la période", bundle: .module),
            spokenValue: sessions.averageMinutes.map { StatsText.durationSpoken(minutes: $0.value) },
            spokenDetails: sessions.averageMinutes.map { [StatsText.minutesDeltaSpoken($0, days: days)] })
    }

    /// « 80 % » et « 32/40 exercices » : les exercices qui ont atteint l'objectif du jour sur chacune de leurs séries.
    private var goalsTile: StatsTileContent {
        let goals = sessions.goals
        return StatsTileContent(
            title: String(localized: "Objectifs atteints", bundle: .module),
            value: StatsText.goalsRate(goals),
            details: goals.isEmpty ? [] : [StatsText.goalsDetail(goals)],
            emptyReason: String(localized: "aucun exercice avec un objectif proposé sur la période", bundle: .module),
            spokenDetails: goals.isEmpty ? nil : [StatsText.goalsDetailSpoken(goals)])
    }
}

// MARK: - Barres

/// Une rangée de barre : le nom et le nombre sur une ligne, la barre dessous. Des rangées SwiftUI plutôt qu'un `Chart` : l'axe
/// Y de Swift Charts posait chaque nom sous la barre de la rangée précédente (PR #35 et #38).
private struct StatsBarRow: View {
    let title: String
    let value: String
    let fraction: Double
    let spokenLabel: String
    let spokenValue: String
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(value)
                    .font(PulseFont.value(.subheadline, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(PulsePalette.text)
            }
            // Le fond reste visible à zéro : la catégorie existe, elle est simplement vide sur la période.
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(StatsInk.zone)
                    RoundedRectangle(cornerRadius: 2).fill(StatsInk.full)
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: barHeight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityValue(spokenValue)
    }
}

/// 1 à 5, 6 à 12, 13 répétitions et plus : les séries de travail chargées, à partir de 3 séances sur la période.
private struct RepZonesCard: View {
    let sessions: SessionStats
    @ScaledMetric(relativeTo: .body) private var rowSpacing: CGFloat = 14

    var body: some View {
        StatsChartCard(title: String(localized: "Zones de répétitions", bundle: .module)) {
            if !sessions.showsRepZones {
                StatsEmptyNote(reason: StatsText.sessionsToGo(sessions.sessionsInPeriod))
            } else if sessions.repZones.allSatisfy({ $0.sets == 0 }) {
                StatsEmptyNote(reason: String(localized: "aucune série de travail chargée sur la période", bundle: .module))
            } else {
                let largest = max(sessions.repZones.map(\.sets).max() ?? 0, 1)
                VStack(alignment: .leading, spacing: rowSpacing) {
                    ForEach(sessions.repZones) { count in
                        StatsBarRow(title: StatsText.repZoneTitle(count.zone), value: "\(count.sets)",
                                    fraction: Double(count.sets) / Double(largest),
                                    spokenLabel: StatsText.repZoneSpoken(count.zone), spokenValue: StatsText.setCount(count.sets))
                    }
                }
                Text(String(localized: "Séries de travail en charge externe ou lestées, échauffements exclus.", bundle: .module))
                    .font(.caption)
                    .foregroundStyle(PulsePalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Les séries validées par type : normales, échauffement, dégressives, à l'échec.
private struct SetTypesCard: View {
    let sessions: SessionStats
    @ScaledMetric(relativeTo: .body) private var rowSpacing: CGFloat = 14

    var body: some View {
        StatsChartCard(title: String(localized: "Séries par type", bundle: .module)) {
            if sessions.setTypes.allSatisfy({ $0.sets == 0 }) {
                StatsEmptyNote(reason: String(localized: "aucune série validée sur la période", bundle: .module))
            } else {
                let largest = max(sessions.setTypes.map(\.sets).max() ?? 0, 1)
                VStack(alignment: .leading, spacing: rowSpacing) {
                    ForEach(sessions.setTypes) { count in
                        StatsBarRow(title: StatsText.setTypeTitle(count.type), value: "\(count.sets)",
                                    fraction: Double(count.sets) / Double(largest),
                                    spokenLabel: StatsText.setTypeTitle(count.type), spokenValue: StatsText.setCount(count.sets))
                    }
                }
            }
        }
    }
}

/// Les cinq routines les plus faites sur la période ; les séances libres sont regroupées.
private struct RoutinesCard: View {
    let routines: [RoutineCount]
    @ScaledMetric(relativeTo: .body) private var rowSpacing: CGFloat = 14

    var body: some View {
        StatsChartCard(title: String(localized: "Routines les plus faites", bundle: .module)) {
            if routines.isEmpty {
                StatsEmptyNote(reason: String(localized: "aucune séance de musculation terminée sur la période", bundle: .module))
            } else {
                let largest = max(routines.map(\.sessions).max() ?? 0, 1)
                VStack(alignment: .leading, spacing: rowSpacing) {
                    ForEach(routines) { routine in
                        StatsBarRow(title: StatsText.routineName(routine), value: "\(routine.sessions)",
                                    fraction: Double(routine.sessions) / Double(largest),
                                    spokenLabel: StatsText.routineName(routine), spokenValue: StatsText.sessionCount(routine.sessions))
                    }
                }
            }
        }
    }
}

#if DEBUG
#Preview("Séances, 30 jours") {
    StatsSectionPreview(period: .month) { snapshot, window in SessionsSection(sessions: snapshot.sessions, window: window) }
}

#Preview("Séances, sans historique") {
    StatsSectionPreview(withHistory: false) { snapshot, window in SessionsSection(sessions: snapshot.sessions, window: window) }
}

#Preview("Séances, accessibilité 3") {
    StatsSectionPreview(period: .month) { snapshot, window in SessionsSection(sessions: snapshot.sessions, window: window) }
        .dynamicTypeSize(.accessibility3)
}
#endif
