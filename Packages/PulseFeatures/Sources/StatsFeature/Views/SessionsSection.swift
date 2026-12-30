import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The Sessions view (after Overload, `SPEC.md` §7.6): the session count, the average perceived effort (RPE), the average
/// duration and the goals reached over the period, then the rep zones, the sets per type and the most done routines.
/// Finished strength sessions only. As in all Stats views, a tile with no value stays in place and says why
/// (`StatsEmptyNote`).
struct SessionsSection: View {
    let sessions: SessionStats
    let window: StatsWindow

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            StatsTileGrid(tiles: [countTile, rpeTile, durationTile, goalsTile])
            RepZonesCard(sessions: sessions)
            SetTypesCard(sessions: sessions)
            RoutinesCard(routines: sessions.routines)
        }
    }

    /// « 12 », « de musculation »: the sessions this view counts. Load also counts runs, bike rides and abandoned
    /// sessions, and says so (« Séances, tous sports »).
    private var countTile: StatsTileContent {
        StatsTileContent(
            title: String(localized: "Séances", bundle: .module),
            value: sessions.sessionsInPeriod > 0 ? "\(sessions.sessionsInPeriod)" : nil,
            details: [String(localized: "de musculation", bundle: .module)],
            emptyReason: Self.noSession,
            spokenTitle: String(localized: "Séances de musculation", bundle: .module),
            spokenDetails: [])
    }

    private static var noSession: String { String(localized: "aucune séance de musculation terminée sur la période", bundle: .module) }

    private var rpeTile: StatsTileContent {
        let days = window.period.days
        return StatsTileContent(
            title: String(localized: "Effort moyen ressenti", bundle: .module),
            value: sessions.averageRPE.map { PulseFormat.decimal($0.value, maxFractionDigits: 1) },
            details: sessions.averageRPE.map {
                [StatsText.rpeDelta($0, days: days, previousSessions: sessions.sessionsInPreviousPeriod)]
            } ?? [],
            emptyReason: sessions.sessionsInPeriod == 0
                ? Self.noSession : String(localized: "aucune série notée sur la période", bundle: .module),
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

    /// « 80 % » and « 32/40 exercices »: the exercises that reached the day's goal on each of their sets.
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

// MARK: - Bars

/// A bar to draw: its name, its count, and what VoiceOver says about it.
private struct StatsBarItem: Identifiable {
    /// Two routines can have the same name: their key tells them apart.
    let id: String
    let title: String
    let count: Int
    let spokenLabel: String
    let spokenValue: String
}

/// Halftone bars (`DotBar`, like Stats › Muscles): the name, the bar proportional to the longest, the count. Rows at zero
/// are not shown: the card gathers them in one sentence below (`StatsBarsNote`). At accessibility sizes, the name
/// and the count on one line, the bar below.
private struct StatsDotBars: View {
    let items: [StatsBarItem]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let largest = max(items.map(\.count).max() ?? 0, 1)
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                        HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.sm) {
                            name(item)
                            Spacer(minLength: PulseSpacing.sm)
                            count(item)
                        }
                        bar(item, largest: largest)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.spokenLabel)
                    .accessibilityValue(item.spokenValue)
                }
            }
        } else {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(items) { item in
                    GridRow {
                        // A long routine name wraps on two lines instead of taking the whole width from the bars.
                        name(item)
                            .lineLimit(2)
                        bar(item, largest: largest)
                        count(item)
                            .gridColumnAlignment(.trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.spokenLabel)
                    .accessibilityValue(item.spokenValue)
                }
            }
        }
    }

    private func name(_ item: StatsBarItem) -> some View {
        Text(item.title)
            .font(.subheadline)
            .foregroundStyle(PulsePalette.text)
    }

    private func bar(_ item: StatsBarItem, largest: Int) -> some View {
        DotBar(fraction: Double(item.count) / Double(largest))
            .frame(minWidth: 64, maxWidth: .infinity)
    }

    private func count(_ item: StatsBarItem) -> some View {
        Text(verbatim: "\(item.count)")
            .font(PulseFont.value(.subheadline, weight: .regular))
            .foregroundStyle(PulsePalette.text2)
    }
}

/// The sentence that gathers the zero rows under the bars (« Aucune série d'échauffement, dégressive ou à l'échec. »), or a
/// reading note: discreet.
private struct StatsBarsNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(PulsePalette.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 1 to 5, 6 to 12, 13 reps and more: loaded working sets, from 3 sessions in the period.
private struct RepZonesCard: View {
    let sessions: SessionStats

    var body: some View {
        StatsChartCard(title: String(localized: "Zones de répétitions", bundle: .module)) {
            if !sessions.showsRepZones {
                StatsEmptyNote(reason: StatsText.sessionsToGo(sessions.sessionsInPeriod))
            } else if sessions.repZones.allSatisfy({ $0.sets == 0 }) {
                StatsEmptyNote(reason: String(localized: "aucune série de travail chargée sur la période", bundle: .module))
            } else {
                StatsDotBars(items: sessions.repZones.filter { $0.sets > 0 }.map { count in
                    StatsBarItem(id: count.zone.rawValue, title: StatsText.repZoneTitle(count.zone), count: count.sets,
                                 spokenLabel: StatsText.repZoneSpoken(count.zone), spokenValue: StatsText.setCount(count.sets))
                })
                if let none = StatsText.noSets(zones: sessions.repZones.filter { $0.sets == 0 }.map(\.zone)) {
                    StatsBarsNote(text: none)
                }
                StatsBarsNote(text: String(localized: "Séries de travail en charge externe ou lestées, échauffements exclus.",
                                           bundle: .module))
            }
        }
    }
}

/// The validated sets per type: normal, warm-up, drop, to failure.
private struct SetTypesCard: View {
    let sessions: SessionStats

    var body: some View {
        StatsChartCard(title: String(localized: "Séries par type", bundle: .module)) {
            if sessions.setTypes.allSatisfy({ $0.sets == 0 }) {
                StatsEmptyNote(reason: String(localized: "aucune série validée sur la période", bundle: .module))
            } else {
                StatsDotBars(items: sessions.setTypes.filter { $0.sets > 0 }.map { count in
                    StatsBarItem(id: count.type.rawValue, title: StatsText.setTypeTitle(count.type), count: count.sets,
                                 spokenLabel: StatsText.setTypeTitle(count.type), spokenValue: StatsText.setCount(count.sets))
                })
                if let none = StatsText.noSets(types: sessions.setTypes.filter { $0.sets == 0 }.map(\.type)) {
                    StatsBarsNote(text: none)
                }
            }
        }
    }
}

/// The five most done routines over the period; free sessions are grouped.
private struct RoutinesCard: View {
    let routines: [RoutineCount]

    var body: some View {
        StatsChartCard(title: String(localized: "Routines les plus faites", bundle: .module)) {
            if routines.isEmpty {
                StatsEmptyNote(reason: String(localized: "aucune séance de musculation terminée sur la période", bundle: .module))
            } else {
                StatsDotBars(items: routines.map { routine in
                    StatsBarItem(id: routine.id, title: StatsText.routineName(routine), count: routine.sessions,
                                 spokenLabel: StatsText.routineName(routine), spokenValue: StatsText.sessionCount(routine.sessions))
                })
            }
        }
    }
}

#if DEBUG
#Preview("Sessions, 30 days") {
    StatsSectionPreview(period: .month) { snapshot, window in SessionsSection(sessions: snapshot.sessions, window: window) }
}

#Preview("Sessions, no history") {
    StatsSectionPreview(withHistory: false) { snapshot, window in SessionsSection(sessions: snapshot.sessions, window: window) }
}

#Preview("Sessions, accessibility 3") {
    StatsSectionPreview(period: .month) { snapshot, window in SessionsSection(sessions: snapshot.sessions, window: window) }
        .dynamicTypeSize(.accessibility3)
}
#endif
