import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The French formats of the Profile page: `PulseFormat` for numbers, dates and race times as in Stats (`StatsText` is
/// internal to its module).
enum ProfileText {
    /// A value that cannot be displayed (not finite) gives « — », like `PulseFormat`.
    private static let dash = "\u{2014}"
    private static let minus = "\u{2212}"
    private static var appLocale: Locale { PulseLocale.current }

    /// « 12 séances · depuis mars 2026 », « 1 séance · depuis mars 2026 »; « Aucune séance pour l'instant » without a session.
    static func sessionsSince(_ count: Int, firstSession: Date?, calendar: Calendar) -> String {
        guard count > 0, let firstSession else { return String(localized: "Aucune séance pour l'instant", bundle: .module) }
        let sessions = count == 1
            ? String(localized: "1 séance", bundle: .module)
            : String(localized: "\(count) séances", bundle: .module)
        let month = firstSession.formatted(style(Date.FormatStyle.dateTime.month(.wide).year(), calendar: calendar))
        return String(localized: "\(sessions) · depuis \(month)", bundle: .module)
    }

    /// « 1 semaine », « 3 semaines » (and « 0 semaine »).
    static func weeks(_ weeks: Int) -> String {
        weeks < 2
            ? String(localized: "\(weeks) semaine", bundle: .module)
            : String(localized: "\(weeks) semaines", bundle: .module)
    }

    /// « semaine » up to 1, « semaines » beyond: the unit under the streak number.
    static func weeksUnit(_ weeks: Int) -> String {
        PulseLocale.takesSingular(Double(weeks))
            ? String(localized: "semaine", bundle: .module) : String(localized: "semaines", bundle: .module)
    }

    /// The line under the My Data exports: session photos are in them, body photos never.
    static var photosExportNote: String {
        String(localized:
            "Les photos de séance sont dans l'export CSV. Les photos de corps n'y sont jamais : exporte-les depuis leur écran.",
            bundle: .module)
    }

    /// « 78,4 kg ».
    static func weight(_ kilograms: Double) -> String {
        guard kilograms.isFinite else { return dash }
        return PulseUnits.current.weight(kilograms, maxFractionDigits: 1)
    }

    /// « −0,8 kg en 30 j », « +1,3 kg en 30 j », « 0 kg en 30 j »: rounded to the tenth, minus sign U+2212.
    static func weightChange(_ kilograms: Double) -> String {
        guard kilograms.isFinite else { return dash }
        let units = PulseUnits.current
        let rounded = (units.displayedWeight(kilograms: kilograms) * 10).rounded() / 10
        let magnitude = PulseFormat.decimal(abs(rounded), maxFractionDigits: 1)
        let signed = rounded > 0 ? "+\(magnitude)" : rounded < 0 ? "\(minus)\(magnitude)" : magnitude
        return String(localized: "\(signed) \(units.weightSymbol) en 30 j", bundle: .module)
    }

    /// « 17,5 % · 12 nov. ».
    static func bodyFat(_ reading: BodyFatReading, calendar: Calendar, today: Date) -> String {
        guard reading.percent.isFinite else { return dash }
        let percent = PulseFormat.percent(PulseFormat.decimal(reading.percent, maxFractionDigits: 1))
        return [percent, shortDate(reading.date, calendar: calendar, today: today)].joined(separator: " · ")
    }

    /// « tendance sur 7 jours », or « dernière mesure le 12 nov. » with no weigh-in for 14 days (spec M7 §14).
    static func trendCaption(_ trend: WeightTrend, calendar: Calendar, today: Date) -> String {
        if trend.isStale, let last = trend.lastMeasured {
            let day = shortDate(last, calendar: calendar, today: today)
            return String(localized: "dernière mesure le \(day)", bundle: .module)
        }
        return String(localized: "tendance sur 7 jours", bundle: .module)
    }

    /// « 78,4 kg », « 17,5 % de masse grasse », or both separated by a middle dot: the value of a measurement row.
    static func measurement(_ measurement: BodyMeasurement) -> String {
        var parts: [String] = []
        if let weight = measurement.weightKg { parts.append(self.weight(weight)) }
        if let fat = measurement.bodyFatPercent, fat.isFinite {
            parts.append(String(localized: "\(PulseFormat.decimal(fat, maxFractionDigits: 1)) % de masse grasse",
                                bundle: .module))
        }
        return parts.isEmpty ? dash : parts.joined(separator: " · ")
    }

    /// « Apple Santé » or « Saisie ».
    static func source(_ source: MeasurementSource) -> String {
        switch source {
        case .appleHealth: String(localized: "Apple Santé", bundle: .module)
        case .manual: String(localized: "Saisie", bundle: .module)
        }
    }

    /// « 28 oct. », or « 28 oct. 2025 » outside the year of `today`: the date of a weigh-in or a record.
    static func shortDate(_ date: Date, calendar: Calendar, today: Date) -> String {
        guard calendar.component(.year, from: date) != calendar.component(.year, from: today) else {
            return date.formatted(style(Date.FormatStyle.dateTime.day().month(.abbreviated), calendar: calendar))
        }
        return fullDate(date, calendar: calendar)
    }

    /// « 12 nov. 2026 ».
    static func fullDate(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(Date.FormatStyle.dateTime.day().month(.abbreviated).year(), calendar: calendar))
    }

    /// « 24:31 », « 1:45:07 »: a race time.
    static func raceTime(seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < 1e12 else { return dash }
        let total = Int(seconds.rounded())
        let hours = total / 3_600
        let minutes = total % 3_600 / 60
        let rest = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, rest)
            : String(format: "%d:%02d", minutes, rest)
    }

    static func runTitle(_ distance: RunDistance) -> String {
        switch distance {
        case .fiveK: String(localized: "5 km", bundle: .module)
        case .tenK: String(localized: "10 km", bundle: .module)
        case .half: String(localized: "Semi-marathon", bundle: .module)
        }
    }

    /// The name of a base lift (`RecordStats.mainLifts`) that has no record yet, so no row named by the catalog.
    static func mainLiftName(_ id: String) -> String {
        switch id {
        case "back-squat-barbell": String(localized: "Squat", bundle: .module)
        case "bench-press-barbell": String(localized: "Développé couché", bundle: .module)
        case "deadlift-barbell": String(localized: "Soulevé de terre", bundle: .module)
        case "overhead-press-barbell": String(localized: "Développé militaire", bundle: .module)
        default: id
        }
    }

    /// « 120 kg » for an estimated 1RM, « 14 reps » for a reps record.
    static func recordValue(_ line: StrengthRecordLine) -> String {
        switch line.kind {
        case .repsAtWeight: String(localized: "\(Int(line.value.rounded())) reps", bundle: .module)
        default: weight(line.value)
        }
    }

    /// « 4 semaines d'affilée », « 10 séances », « Premier mois complet ».
    static func badgeTitle(_ kind: BadgeKind) -> String {
        switch kind {
        case let .streak(weeks): String(localized: "\(weeks) semaines d'affilée", bundle: .module)
        case let .sessions(count): String(localized: "\(count) séances", bundle: .module)
        case .firstFullMonth: String(localized: "Premier mois complet", bundle: .module)
        }
    }

    /// « 9 / 12 semaines », « 37 / 50 séances »; the first month counts the successful weeks of its best month.
    static func badgeProgress(_ badge: Badge) -> String {
        switch badge.kind {
        case .streak, .firstFullMonth: String(localized: "\(badge.current) / \(badge.goal) semaines", bundle: .module)
        case .sessions: String(localized: "\(badge.current) / \(badge.goal) séances", bundle: .module)
        }
    }

    // MARK: Settings

    /// The name of a type read from Apple Health.
    static func healthKind(_ kind: HealthSampleKind) -> String {
        switch kind {
        case .sdnn: String(localized: "VFC", bundle: .module)
        case .restingHeartRate: String(localized: "FC au repos", bundle: .module)
        case .heartRate: String(localized: "Fréquence cardiaque", bundle: .module)
        case .sleep: String(localized: "Sommeil", bundle: .module)
        case .run: String(localized: "Courses", bundle: .module)
        case .ride: String(localized: "Vélo", bundle: .module)
        case .bodyMass: String(localized: "Poids", bundle: .module)
        case .bodyFat: String(localized: "Masse grasse", bundle: .module)
        case .otherWorkout: String(localized: "Autres entraînements", bundle: .module)
        }
    }

    /// « 8 h », « 7 h 30 »: a sleep goal.
    static func sleepGoal(minutes: Int) -> String {
        PulseFormat.duration(minutes: minutes)
    }

    /// « Selon mes nuits (07:00) » with the measured usual wake-up time, « Selon mes nuits » without it. The time is displayed,
    /// never written.
    static func followsNights(habitual: Int?) -> String {
        guard let habitual else { return String(localized: "Selon mes nuits", bundle: .module) }
        return String(localized: "Selon mes nuits (\(SleepPlan.clockText(minutes: habitual)))", bundle: .module)
    }

    /// « Coucher conseillé : 22:45 en semaine, 00:45 le week-end. », with only the known day, or the prompt to pick a wake-up time.
    static func advisedBedtime(weekday: Int?, weekend: Int?) -> String {
        switch (weekday.map { SleepPlan.clockText(minutes: $0) }, weekend.map { SleepPlan.clockText(minutes: $0) }) {
        case let (weekday?, weekend?):
            String(localized: "Coucher conseillé : \(weekday) en semaine, \(weekend) le week-end.", bundle: .module)
        case let (weekday?, nil): String(localized: "Coucher conseillé : \(weekday) en semaine.", bundle: .module)
        case let (nil, weekend?): String(localized: "Coucher conseillé : \(weekend) le week-end.", bundle: .module)
        case (nil, nil): String(localized: "Choisis une heure de réveil pour obtenir un coucher conseillé.", bundle: .module)
        }
    }

    /// « 30 min avant », « 1 h avant »: the lead time of the bedtime reminder.
    static func bedtimeLead(minutes: Int) -> String {
        String(localized: "\(PulseFormat.duration(minutes: minutes)) avant", bundle: .module)
    }

    static func sex(_ sex: Sex) -> String {
        switch sex {
        case .female: String(localized: "Femme", bundle: .module)
        case .male: String(localized: "Homme", bundle: .module)
        case .unspecified: String(localized: "Non précisé", bundle: .module)
        }
    }

    /// « 12 nov. 2026 à 07:30 »: the last Apple Health read.
    static func dateTime(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(Date.FormatStyle.dateTime.day().month(.abbreviated).year().hour().minute(), calendar: calendar))
    }

    /// The format in the app's language (`PulseLocale`), in the given calendar and time zone.
    static func style(_ base: Date.FormatStyle, calendar: Calendar) -> Date.FormatStyle {
        var style = base
        style.locale = appLocale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style
    }
}
