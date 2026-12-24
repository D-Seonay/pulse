import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// The year review texts (« Ton année avec Pulse »): the formatted figures, the page sentences and what VoiceOver reads for
/// each. Informal second person, with no exclamation mark and no health promise.
enum YearReviewText {
    // MARK: Period

    /// « 2026 », without a thousands separator.
    static func year(_ year: Int) -> String { String(year) }

    /// « Ton année 2026 »: the title of the Stats card and of the Profile row.
    static func title(year: Int) -> String {
        String(localized: "Ton année \(self.year(year))", bundle: .module)
    }

    /// « depuis le 24 novembre » when the first session falls in the year, « toute l'année » once the year is over,
    /// « depuis le début de l'année » otherwise. Lowercase: it follows the number of sessions.
    static func period(start: Date, startsMidYear: Bool, isComplete: Bool, calendar: Calendar) -> String {
        if startsMidYear {
            let day = StatsText.dayMonth(start, calendar: calendar)
            return String(localized: "depuis le \(day)", bundle: .module)
        }
        return isComplete ? String(localized: "toute l'année", bundle: .module)
            : String(localized: "depuis le début de l'année", bundle: .module)
    }

    static func period(_ review: YearReview, calendar: Calendar) -> String {
        period(start: review.start, startsMidYear: review.startsMidYear, isComplete: review.isComplete, calendar: calendar)
    }

    /// The period at the start of a line: « Depuis le 24 novembre ».
    static func capitalizedPeriod(_ review: YearReview, calendar: Calendar) -> String {
        capitalized(period(review, calendar: calendar))
    }

    /// « 142 séances · depuis le début de l'année »: the line of the Stats and Profile card.
    static func teaser(_ summary: YearReviewSummary, calendar: Calendar) -> String {
        let period = period(start: summary.start, startsMidYear: summary.startsMidYear, isComplete: summary.isComplete,
                            calendar: calendar)
        return "\(sessions(summary.sessions)) · \(period)"
    }

    static func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased(with: PulseLocale.current) + text.dropFirst()
    }

    // MARK: Figures

    /// « 142 séances », « 1 séance ».
    static func sessions(_ count: Int) -> String {
        count == 1 ? String(localized: "1 séance", bundle: .module) : String(localized: "\(count) séances", bundle: .module)
    }

    /// The number alone and its word: « 142 » and « séances ».
    static func sessionsWord(_ count: Int) -> String {
        count == 1 ? String(localized: "séance", bundle: .module) : String(localized: "séances", bundle: .module)
    }

    /// « 118 h » above 10 hours, to the nearest hour; « 7 h 40 » or « 45 min » below.
    static func hours(minutes: Double) -> String {
        guard minutes.isFinite, minutes >= 0 else { return StatsText.dash }
        guard minutes >= 600 else { return StatsText.duration(minutes: minutes) }
        return PulseFormat.duration(minutes: Int((minutes / 60).rounded()) * 60)
    }

    /// « 412,3 t » in kilos from one tonne, « 850 kg » below; « 909 000 lb » in pounds.
    static func tonnage(kilograms: Double) -> String {
        let units = PulseUnits.current
        guard units.weightUnit == .kg else { return units.weight(kilograms, maxFractionDigits: 0, grouped: true) }
        guard kilograms >= 1_000 else { return units.weight(kilograms, maxFractionDigits: 0, grouped: true) }
        let tonnes = kilograms / 1_000
        let number = PulseFormat.grouped(tonnes, maxFractionDigits: tonnes >= 100 ? 0 : 1)
        return String(localized: "\(number) t", bundle: .module, comment: "Tonnes : le tonnage d'une année")
    }

    /// « 640 km » above 100 km, « 48,2 km » below; in miles according to the setting.
    static func distance(meters: Double) -> String {
        PulseUnits.current.distance(meters: meters, maxFractionDigits: meters >= 100_000 ? 0 : 1, grouped: true)
    }

    /// « 12 semaines », « 1 semaine ».
    static func weeks(_ count: Int) -> String {
        count < 2 ? String(localized: "\(count) semaine", bundle: .module) : String(localized: "\(count) semaines", bundle: .module)
    }

    /// « mars », the month in full and lowercase (« March » in English), in the calendar's time zone.
    static func month(_ date: Date, calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.month(.wide)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// « janv. », « déc. »: the month mark under the grid.
    static func shortMonth(_ date: Date, calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.month(.abbreviated)
        style.locale = PulseLocale.current
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// Below this number of weeks, the grid only carries its two ends: quarter marks would overlap there.
    static let quarterMarksMinimumWeeks = 20

    /// The quarter marks under the grid: for each January 1, April 1, July 1 and October 1 that the grid contains, the column
    /// of its week and the short month. An upcoming month is written too: the grid already shows its days, barely.
    /// The following January 1, in the last column, is not in the year: it is not written.
    static func quarterMarks(_ weeks: [[YearDay]], year: Int, calendar: Calendar) -> [(column: Int, label: String)] {
        weeks.enumerated().compactMap { column, week in
            week.first { day in
                calendar.component(.year, from: day.date) == year && calendar.component(.day, from: day.date) == 1
                    && [1, 4, 7, 10].contains(calendar.component(.month, from: day.date))
            }
            .map { (column: column, label: shortMonth($0.date, calendar: calendar)) }
        }
    }

    /// « 16 jours d'entraînement », « 1 jour d'entraînement ».
    static func trainedDays(_ count: Int) -> String {
        count == 1 ? String(localized: "1 jour d'entraînement", bundle: .module)
            : String(localized: "\(count) jours d'entraînement", bundle: .module)
    }

    /// « du 2 mars au 24 mai »: from the Monday of the first week of the streak to the Sunday of the last, without leaving the
    /// covered period (a streak that starts the week of the first session starts on the day of that session).
    static func streakRange(_ streak: BestStreak, review: YearReview, calendar: Calendar) -> String {
        let end = review.end
        let sunday = calendar.date(byAdding: .day, value: 6, to: streak.lastWeek) ?? streak.lastWeek
        let first = StatsText.dayMonth(max(streak.firstWeek, review.start), calendar: calendar)
        let last = StatsText.dayMonth(min(sunday, end), calendar: calendar)
        return String(localized: "du \(first) au \(last)", bundle: .module)
    }

    /// « 100 → 117,5 kg ».
    static func gainRange(_ gain: YearRecordGain) -> String {
        let units = PulseUnits.current
        let from = units.weightNumber(gain.fromKg, maxFractionDigits: 1, grouped: true)
        let to = units.weightNumber(gain.toKg, maxFractionDigits: 1, grouped: true)
        return "\(from) → \(to) \(units.weightSymbol)"
    }

    /// « +17,5 kg ».
    static func gainDelta(_ gain: YearRecordGain) -> String {
        "+" + PulseUnits.current.weight(gain.gainKg, maxFractionDigits: 1, grouped: true)
    }

    /// « 412 séries »: the weighted sets of the year, rounded to the unit.
    static func sets(_ sets: Double) -> String {
        StatsText.setsText(sets.rounded())
    }

    /// « 62 → 58 », of a measurement rounded to the unit.
    static func change(_ change: YearBodyChange) -> String {
        "\(PulseFormat.integer(change.first, unit: nil)) → \(PulseFormat.integer(change.last, unit: nil))"
    }

    /// « février → novembre ».
    static func months(_ change: YearBodyChange, calendar: Calendar) -> String {
        "\(month(change.firstMonth, calendar: calendar)) → \(month(change.lastMonth, calendar: calendar))"
    }

    /// « 38 → 34 » and « ans »; « 22 ans → 20 ans ou moins » as one block when a bound is hit.
    static func fitnessAge(_ change: YearFitnessAgeChange) -> (number: String, unit: String) {
        guard change.then.bound == nil, change.now.bound == nil else {
            return ("\(FitnessAgeText.age(change.then)) → \(FitnessAgeText.age(change.now))", "")
        }
        let parts = FitnessAgeText.ageParts(change.now)
        return ("\(change.then.years) → \(parts.number)", parts.unit)
    }

    /// The rule for counting sets, under the muscles.
    static var setsNote: String {
        String(localized: "En séries de travail : une série compte entière pour le muscle principal, à moitié pour les autres.",
               bundle: .module)
    }

    /// « 1RM estimé ».
    static var estimatedOneRepMax: String { String(localized: "1RM estimé", bundle: .module) }

    /// « FC repos », « VFC », « Âge de forme »: the names of the rows of the Body page.
    static var restingHeartRate: String { String(localized: "FC repos", bundle: .module) }
    static var hrv: String { String(localized: "VFC", bundle: .module) }
    static var fitnessAgeName: String { String(localized: "Âge de forme", bundle: .module) }

    /// The name of a page, as a mono label.
    static func eyebrow(_ page: YearReviewPage, year: Int) -> String {
        switch page {
        case .intro: String(localized: "Ton année avec Pulse", bundle: .module)
        case .volume: String(localized: "Volume", bundle: .module)
        case .regularity: String(localized: "Régularité", bundle: .module)
        case .records: String(localized: "Records", bundle: .module)
        case .muscles: String(localized: "Muscles", bundle: .module)
        case .body: String(localized: "Corps", bundle: .module)
        case .closing: title(year: year)
        }
    }

    /// « 3 sur 7 »: the position of the page, for VoiceOver.
    static func position(_ index: Int, of count: Int) -> String {
        String(localized: "Page \(index + 1) sur \(count)", bundle: .module)
    }
}
