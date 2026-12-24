import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The sentences that replace empty rows: zero-count categories under bars, months under the attendance grid. Pure functions,
/// tested in French and English. A tile with no value says why in its place instead (`StatsEmptyNote`).
extension StatsText {
    // MARK: Lists

    /// « A », « A ou B », « A, B ou C ».
    static func orList(_ items: [String]) -> String {
        items.formatted(.list(type: .or).locale(PulseLocale.current))
    }

    // MARK: Zero-count categories

    /// « Aucune série d'échauffement, dégressive ou à l'échec. »: the types with no validated set, in one sentence under the bars,
    /// instead of a row and an empty bar each. `nil` when no type is at zero.
    static func noSets(types: [SetType]) -> String? {
        noSets(types.map { type in
            switch type {
            case .working: String(localized: "normale", bundle: .module)
            case .warmup: String(localized: "d'échauffement", bundle: .module)
            case .drop: String(localized: "dégressive", bundle: .module)
            case .failure: String(localized: "à l'échec", bundle: .module)
            }
        })
    }

    /// « Aucune série de 13 reps et plus. », « Aucune série de 1 à 5 reps ou 13 reps et plus. »: the rep zones with no sets.
    /// `nil` when no zone is at zero.
    static func noSets(zones: [RepZone]) -> String? {
        guard !zones.isEmpty else { return nil }
        return String(localized: "Aucune série de \(orList(zones.map(repZoneTitle))).", bundle: .module)
    }

    private static func noSets(_ kinds: [String]) -> String? {
        guard !kinds.isEmpty else { return nil }
        return String(localized: "Aucune série \(orList(kinds)).", bundle: .module)
    }

    // MARK: Attendance

    /// « Début de séance le plus fréquent : 18 h ».
    static func usualHourLine(_ hour: Int) -> String {
        let time = String(localized: "\(hour) h", bundle: .module)
        return String(localized: "Début de séance le plus fréquent : \(time)", bundle: .module)
    }

    /// The same, spoken: « Début de séance le plus fréquent : 18 heures ».
    static func usualHourSpoken(_ hour: Int) -> String {
        String(localized: "Début de séance le plus fréquent : \(PulseSpoken.clock(hour: hour, minute: 0))", bundle: .module)
    }

    /// The date marker of the attendance grid: for each column (one week), the month that starts in it, in short form
    /// (« nov. »), else `nil`. A month that starts on an upcoming day of the current week is not written yet.
    static func attendanceMonthLabels(weeks: [[AttendanceDay]], calendar: Calendar) -> [String?] {
        var style = Date.FormatStyle.dateTime.month(.abbreviated)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return weeks.map { week in
            week.first { !$0.isFuture && calendar.component(.day, from: $0.date) == 1 }.map { $0.date.formatted(style) }
        }
    }
}
