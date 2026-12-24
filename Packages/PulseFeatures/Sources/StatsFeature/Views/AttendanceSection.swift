import Foundation
import PulseDesignSystem
import PulseServices
import SwiftUI

/// The Attendance view (spec M7 §9): the matrix of the last 16 weeks, then the current streak, the best streak and the
/// consistency on one line, and the usual hour as a sentence. The session count and their average duration are in the
/// Sessions view. As in all Stats views, a tile with no value stays in place and says why (`StatsEmptyNote`).
struct AttendanceSection: View {
    let attendance: AttendanceStats
    let window: StatsWindow

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            // Under the period chips: most of the view's figures do not follow them. With no session, nothing to specify.
            if attendance.sessionsTotal > 0 {
                StatsNote(text: Self.periodNote)
            }
            AttendanceMatrixCard(weeks: attendance.weeks, calendar: window.calendar)
            StatsTileGrid(tiles: [streakTile, bestTile, regularityTile], columns: 3, compactTitleLines: 2)
            if let hour = attendance.usualHour {
                Text(StatsText.usualHourLine(hour))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, PulseSpacing.xs)
                    .accessibilityLabel(StatsText.usualHourSpoken(hour))
            }
        }
    }

    private static var noSessionYet: String { String(localized: "aucune séance validée pour l'instant", bundle: .module) }

    /// What the chosen period changes in the view: only the consistency and the usual hour. The grid always covers
    /// 16 weeks, the current streak and the best streak the whole history (`AttendanceStats.make`).
    static var periodNote: String {
        String(localized: """
            Seules la régularité et l'heure de début la plus fréquente suivent la période choisie ; la grille montre toujours \
            les 16 dernières semaines.
            """, bundle: .module)
    }

    /// « 1 semaine », « 3 semaines » (and « 0 semaine »).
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

    /// « 6 semaines, du 7 sept. au 18 oct. »: from the Monday of the first week to the Sunday of the last, without going past
    /// today when the streak ends with the current week.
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
        // Written: the goal alone, the tile is narrow. Spoken: what the percentage counts, then the goal.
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

// MARK: - Matrix

/// Sixteen columns of seven dots (Monday at the top, the current week on the right), with five ink levels. VoiceOver reads it
/// week by week, with the trained days as the value.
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
                    HStack(alignment: .top, spacing: PulseSpacing.xs) {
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
        VStack(spacing: PulseSpacing.xs) {
            ForEach(week) { day in
                AttendanceDot(level: day.isFuture ? nil : day.level, isActivity: !day.isFuture && day.level == 0 && day.hasActivity)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StatsText.attendanceWeekLabel(week: week, isCurrent: isCurrent, calendar: calendar))
        .accessibilityValue(StatsText.attendanceDays(week: week, calendar: calendar))
    }

    /// The date marker: the month, in short form, under the column of the week where it starts. Same columns as the grid; the
    /// name overflows its column to the right (to the left for the last one): two month starts are at least four columns
    /// apart. Hidden from VoiceOver, which already reads the date of each week.
    private var months: some View {
        let labels = StatsText.attendanceMonthLabels(weeks: weeks, calendar: calendar)
        return HStack(alignment: .top, spacing: PulseSpacing.xs) {
            ForEach(labels.indices, id: \.self) { index in
                // The hidden text gives the row height, at any text size.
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

    /// « Lundi en haut · Charge : moins ○ ● ● ● ● plus »: the reading direction and the ink scale; on two lines when it does not
    /// fit. Then the neutral mark of the other Apple Health workouts, when the grid shows some.
    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    reading
                    Spacer(minLength: PulseSpacing.sm)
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

/// A dot: tinted paper at 0, increasingly full ink from 1 to 4; an upcoming day (`nil`) is not drawn. A day with no session
/// but with another Apple Health workout (`isActivity`) keeps its background, ringed in ink: a neutral mark, which says no
/// intensity.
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
#Preview("Consistency, 30 days") {
    StatsSectionPreview(period: .month) { snapshot, window in
        AttendanceSection(attendance: snapshot.attendance, window: window)
    }
}

#Preview("Consistency, 1 year") {
    StatsSectionPreview(period: .year) { snapshot, window in
        AttendanceSection(attendance: snapshot.attendance, window: window)
    }
}

#Preview("Consistency, no history") {
    StatsSectionPreview(withHistory: false) { snapshot, window in
        AttendanceSection(attendance: snapshot.attendance, window: window)
    }
}

#Preview("Consistency, accessibility 3") {
    StatsSectionPreview(period: .month) { snapshot, window in
        AttendanceSection(attendance: snapshot.attendance, window: window)
    }
    .dynamicTypeSize(.accessibility3)
}
#endif
