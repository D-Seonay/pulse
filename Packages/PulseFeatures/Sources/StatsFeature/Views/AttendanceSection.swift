import Foundation
import PulseDesignSystem
import PulseServices
import SwiftUI

/// La vue Assiduité (spec M7 §9) : la matrice des 16 dernières semaines, puis la série en cours, la meilleure série et la
/// régularité sur une ligne, et l'heure habituelle d'une phrase. Le nombre de séances et leur durée moyenne sont dans la vue
/// Séances. Une tuile sans valeur ne prend pas de place : une carte la nomme en bas de vue.
struct AttendanceSection: View {
    let attendance: AttendanceStats
    let window: StatsWindow

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            // Sous les puces de période : la plupart des chiffres de la vue ne les suivent pas. Sans séance, rien à préciser.
            if attendance.sessionsTotal > 0 {
                StatsNote(text: Self.periodNote)
            }
            AttendanceMatrixCard(weeks: attendance.weeks, calendar: window.calendar)
            let tiles = [streakTile, bestTile, regularityTile]
            StatsTileRow(tiles: tiles, compactTitleLines: 2)
            if let hour = attendance.usualHour {
                Text(StatsText.usualHourLine(hour))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .accessibilityLabel(StatsText.usualHourSpoken(hour))
            }
            // Sans aucune séance, la matrice le dit déjà.
            StatsMissingCard(tiles: attendance.sessionsTotal == 0 ? [] : tiles)
        }
    }

    private static var noSessionYet: String { String(localized: "aucune séance validée pour l'instant", bundle: .module) }

    /// Ce que la période choisie change dans la vue : la régularité et l'heure habituelle seulement. La grille couvre toujours
    /// 16 semaines, la série en cours et le record d'affilée tout l'historique (`AttendanceStats.make`).
    static var periodNote: String {
        String(localized: """
            Seules la régularité et l'heure de début la plus fréquente suivent la période choisie ; la grille montre toujours \
            les 16 dernières semaines.
            """, bundle: .module)
    }

    /// « 1 semaine », « 3 semaines » (et « 0 semaine »).
    static func weeksText(_ weeks: Int) -> String {
        weeks < 2
            ? String(localized: "\(weeks) semaine", bundle: .module)
            : String(localized: "\(weeks) semaines", bundle: .module)
    }

    private var streakTile: StatsTileContent {
        var details: [String] = []
        var spoken: [String] = []
        if let week = attendance.streak.currentWeek {
            details.append(String(localized: "cette semaine \(week.count) / \(week.target)", bundle: .module))
            spoken.append(String(localized: "cette semaine \(PulseSpoken.outOf(week.count, week.target))", bundle: .module))
        }
        return StatsTileContent(title: String(localized: "D'affilée", bundle: .module),
                                value: attendance.sessionsTotal > 0 ? Self.weeksText(attendance.streak.streak) : nil,
                                details: details, emptyReason: Self.noSessionYet, spokenDetails: spoken)
    }

    /// « 6 semaines, du 7 sept. au 18 oct. » : du lundi de la première semaine au dimanche de la dernière, sans dépasser
    /// aujourd'hui quand la série finit par la semaine en cours.
    private var bestTile: StatsTileContent {
        let calendar = window.calendar
        var details: [String] = []
        var spoken: [String] = []
        if let best = attendance.best {
            let sunday = calendar.date(byAdding: .day, value: 6, to: best.lastWeek) ?? best.lastWeek
            let last = min(sunday, window.today)
            let start = StatsText.shortDate(best.firstWeek, calendar: calendar, today: window.today)
            let end = StatsText.shortDate(last, calendar: calendar, today: window.today)
            details.append(String(localized: "du \(start) au \(end)", bundle: .module))
            let spokenStart = StatsText.spokenDate(best.firstWeek, calendar: calendar, today: window.today)
            let spokenEnd = StatsText.spokenDate(last, calendar: calendar, today: window.today)
            spoken.append(String(localized: "du \(spokenStart) au \(spokenEnd)", bundle: .module))
        }
        let target = attendance.streak.currentWeek?.target ?? 1
        let reason = target == 1
            ? String(localized: "aucune semaine n'a encore atteint l'objectif de 1 séance", bundle: .module)
            : String(localized: "aucune semaine n'a encore atteint l'objectif de \(target) séances", bundle: .module)
        return StatsTileContent(title: String(localized: "Record d'affilée", bundle: .module),
                                value: attendance.best.map { Self.weeksText($0.weeks) }, details: details,
                                emptyReason: reason,
                                emptyTitle: String(localized: "Pas encore de semaine réussie", bundle: .module),
                                spokenDetails: spoken)
    }

    private var regularityTile: StatsTileContent {
        // Écrit : l'objectif seul, la tuile est étroite. Dit : ce que le pourcentage compte, puis l'objectif.
        var details: [String] = []
        var spoken = [String(localized: "semaines réussies sur la période", bundle: .module)]
        if let target = attendance.streak.currentWeek?.target {
            let goal = target == 1
                ? String(localized: "objectif 1 séance par semaine", bundle: .module)
                : String(localized: "objectif \(target) séances par semaine", bundle: .module)
            details.append(goal)
            spoken.append(goal)
        } else {
            details = spoken
        }
        return StatsTileContent(title: String(localized: "Régularité", bundle: .module),
                                value: attendance.regularity.map { PulseFormat.integer($0 * 100, unit: "%") },
                                details: details,
                                emptyReason: String(localized: "aucune semaine à juger sur la période", bundle: .module),
                                spokenDetails: spoken)
    }
}

// MARK: - Matrice

/// Seize colonnes de sept pastilles (lundi en haut, la semaine en cours à droite), à cinq niveaux d'encre. VoiceOver la lit
/// semaine par semaine, avec les jours entraînés en valeur.
private struct AttendanceMatrixCard: View {
    let weeks: [[AttendanceDay]]
    let calendar: Calendar
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 10

    var body: some View {
        StatsChartCard(title: String(localized: "16 dernières semaines", bundle: .module)) {
            if weeks.joined().allSatisfy({ $0.level == 0 && !$0.hasActivity }) {
                StatsEmptyNote(reason: String(localized: "aucune séance validée sur les 16 dernières semaines", bundle: .module))
            } else {
                VStack(spacing: 6) {
                    HStack(alignment: .top, spacing: 4) {
                        ForEach(weeks.indices, id: \.self) { index in
                            column(weeks[index], isCurrent: index == weeks.count - 1)
                        }
                    }
                    months
                }
                legend
            }
        }
    }

    private func column(_ week: [AttendanceDay], isCurrent: Bool) -> some View {
        VStack(spacing: 4) {
            ForEach(week) { day in
                AttendanceDot(level: day.isFuture ? nil : day.level, isActivity: !day.isFuture && day.level == 0 && day.hasActivity)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StatsText.attendanceWeekLabel(week: week, isCurrent: isCurrent, calendar: calendar))
        .accessibilityValue(StatsText.attendanceDays(week: week, calendar: calendar))
    }

    /// Le repère de date : le mois, en court, sous la colonne de la semaine où il commence. Mêmes colonnes que la grille ; le
    /// nom déborde de sa colonne vers la droite (vers la gauche pour la dernière) : deux débuts de mois sont à quatre colonnes
    /// au moins l'un de l'autre. Tu à VoiceOver, qui lit déjà la date de chaque semaine.
    private var months: some View {
        let labels = StatsText.attendanceMonthLabels(weeks: weeks, calendar: calendar)
        return HStack(alignment: .top, spacing: 4) {
            ForEach(labels.indices, id: \.self) { index in
                // Le texte caché donne la hauteur de la ligne, à toute taille de texte.
                Text(verbatim: "0")
                    .hidden()
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: index == labels.count - 1 ? .trailing : .leading) {
                        if let label = labels[index] {
                            Text(label).fixedSize()
                        }
                    }
            }
        }
        .font(PulseFont.eyebrow)
        .foregroundStyle(PulsePalette.muted)
        .accessibilityHidden(true)
    }

    /// « Lundi en haut · Charge : moins ○ ● ● ● ● plus » : le sens de lecture et l'échelle d'encre ; sur deux lignes quand elle ne tient
    /// pas. Puis la marque neutre des autres entraînements d'Apple Santé, quand la grille en montre.
    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    reading
                    Spacer(minLength: 8)
                    scale
                }
                VStack(alignment: .leading, spacing: 6) {
                    reading
                    HStack(spacing: 6) { scale }
                }
            }
            if weeks.joined().contains(where: { $0.level == 0 && $0.hasActivity }) {
                HStack(spacing: 6) {
                    AttendanceDot(level: 0, isActivity: true).frame(width: swatch)
                    Text(String(localized: "Autre entraînement d'Apple Santé", bundle: .module))
                }
            }
        }
        .font(.caption)
        .foregroundStyle(PulsePalette.muted)
        .accessibilityHidden(true)
    }

    private var reading: some View {
        Text(String(localized: "Lundi en haut", bundle: .module))
    }

    @ViewBuilder
    private var scale: some View {
        Text(String(localized: "Charge : moins", bundle: .module))
        ForEach(0..<StatsInk.attendanceOpacities.count, id: \.self) { level in
            AttendanceDot(level: level).frame(width: swatch)
        }
        Text(String(localized: "plus", bundle: .module))
    }
}

/// Une pastille : le papier teinté à 0, l'encre de plus en plus pleine de 1 à 4 ; un jour à venir (`nil`) n'est pas dessiné. Un
/// jour sans séance mais avec un autre entraînement d'Apple Santé (`isActivity`) garde son fond, cerclé d'encre : une marque
/// neutre, qui ne dit pas d'intensité.
private struct AttendanceDot: View {
    let level: Int?
    var isActivity = false

    private static let inks = StatsInk.attendanceOpacities.map { PulsePalette.ink.opacity($0) }

    var body: some View {
        Circle()
            .fill(fill)
            .overlay {
                if isActivity { Circle().strokeBorder(PulsePalette.ink, lineWidth: 1.5) }
            }
            .aspectRatio(1, contentMode: .fit)
    }

    private var fill: Color {
        guard let level else { return .clear }
        return Self.inks[min(max(level, 0), Self.inks.count - 1)]
    }
}

#if DEBUG
#Preview("Assiduité, 30 jours") {
    StatsSectionPreview(period: .month) { snapshot, window in
        AttendanceSection(attendance: snapshot.attendance, window: window)
    }
}

#Preview("Assiduité, 1 an") {
    StatsSectionPreview(period: .year) { snapshot, window in
        AttendanceSection(attendance: snapshot.attendance, window: window)
    }
}

#Preview("Assiduité, sans historique") {
    StatsSectionPreview(withHistory: false) { snapshot, window in
        AttendanceSection(attendance: snapshot.attendance, window: window)
    }
}

#Preview("Assiduité, accessibilité 3") {
    StatsSectionPreview(period: .month) { snapshot, window in
        AttendanceSection(attendance: snapshot.attendance, window: window)
    }
    .dynamicTypeSize(.accessibility3)
}
#endif
