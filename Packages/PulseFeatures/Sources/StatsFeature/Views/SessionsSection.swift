import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La vue Séances (d'après Overload, `SPEC.md` §7.6) : le nombre de séances, le RPE moyen, la durée moyenne et les objectifs
/// atteints sur la période, puis les zones de répétitions, les séries par type et les routines les plus faites. Les séances de
/// musculation terminées seulement. Une tuile sans valeur ne prend pas de place en haut : une carte la nomme en bas de vue.
struct SessionsSection: View {
    let sessions: SessionStats
    let window: StatsWindow

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            let tiles = [countTile, rpeTile, durationTile, goalsTile]
            StatsTileRow(tiles: tiles, compactTitleLines: 2)
            RepZonesCard(sessions: sessions)
            SetTypesCard(sessions: sessions)
            RoutinesCard(routines: sessions.routines)
            // Sans séance, les cartes du dessus le disent déjà : seules les tuiles qui pourraient avoir une valeur sont nommées.
            StatsMissingCard(tiles: sessions.sessionsInPeriod == 0 ? [] : tiles)
        }
    }

    /// « 12 », « de musculation » : les séances que cette vue compte. La Charge compte aussi les courses, les vélos et les
    /// séances abandonnées, et le dit (« Séances, tous sports »).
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

/// Une barre à tracer : son nom, son nombre, et ce que VoiceOver en dit.
private struct StatsBarItem: Identifiable {
    /// Deux routines peuvent porter le même nom : leur clé les distingue.
    let id: String
    let title: String
    let count: Int
    let spokenLabel: String
    let spokenValue: String
}

/// Des barres en trame (`DotBar`, comme Stats › Muscles) : le nom, la barre proportionnelle à la plus longue, le nombre. Les
/// lignes à zéro n'y sont pas : la carte les réunit en une phrase dessous (`StatsBarsNote`). Aux tailles d'accessibilité, le nom
/// et le nombre sur une ligne, la barre dessous.
private struct StatsDotBars: View {
    let items: [StatsBarItem]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let largest = max(items.map(\.count).max() ?? 0, 1)
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            name(item)
                            Spacer(minLength: 8)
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
                        name(item)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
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
            .frame(maxWidth: .infinity)
    }

    private func count(_ item: StatsBarItem) -> some View {
        Text(verbatim: "\(item.count)")
            .font(PulseFont.value(.subheadline, weight: .regular))
            .foregroundStyle(PulsePalette.text2)
    }
}

/// La phrase qui réunit les lignes à zéro sous les barres (« Aucune série d'échauffement, dégressive ou à l'échec. »), ou une
/// précision de lecture : discrète.
private struct StatsBarsNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(PulsePalette.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 1 à 5, 6 à 12, 13 répétitions et plus : les séries de travail chargées, à partir de 3 séances sur la période.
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

/// Les séries validées par type : normales, échauffement, dégressives, à l'échec.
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

/// Les cinq routines les plus faites sur la période ; les séances libres sont regroupées.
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
