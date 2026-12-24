import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// A supplement's detail screen: what reads on it, read back from today's overview, and its 30-day history.
extension SupplementsModel {
    /// The non-archived supplement, up to date; `nil` if it was archived or no longer exists.
    public func supplement(id: UUID) -> Supplement? {
        overview.supplements.first { $0.id == id }
    }

    /// The supplement's 30-day history; `nil` when the read fails (the detail screen then keeps the previous one).
    public func history(for id: UUID) async -> SupplementHistory? {
        try? await environment.service.history(supplementID: id)
    }

    // MARK: - Texts

    /// « Pris à 8:04 », « Prévu à 8:00 », « Prévu après la séance », or « Pas prévu aujourd'hui ».
    static func todayStatus(_ item: SupplementDueItem?, calendar: Calendar) -> String {
        guard let item else { return String(localized: "Pas prévu aujourd'hui", bundle: .module) }
        if let intake = item.intake {
            return String(localized: "Pris à \(time(of: intake.takenAt, calendar: calendar))", bundle: .module)
        }
        if item.supplement.timing == .afterWorkout && !item.isWorkoutFinished {
            return String(localized: "Prévu après la séance", bundle: .module)
        }
        return String(localized: "Prévu à \(SupplementText.time(minutes: item.plannedMinutes))", bundle: .module)
    }

    /// « Heure fixe · 8:00 », « Au coucher · 22:30 », « Avant la séance », « Après la séance »: the intake timing. The bedtime
    /// time is today's when it is due (it follows the nights), otherwise its fixed time.
    static func scheduleText(_ supplement: Supplement, item: SupplementDueItem?) -> String {
        let label = SupplementText.timing(supplement.timing)
        switch supplement.timing {
        case .fixedTime:
            return "\(label) · \(SupplementText.time(minutes: supplement.timeOfDayMinutes ?? 8 * 60))"
        case .bedtime:
            let minutes = item?.plannedMinutes ?? supplement.timeOfDayMinutes ?? 22 * 60 + 30
            return "\(label) · \(SupplementText.time(minutes: minutes))"
        case .beforeWorkout, .afterWorkout:
            return label
        }
    }

    /// « Tous les jours », « Jours d'entraînement », or the chosen days in short form: « lun., mer., ven. ».
    static func daysText(_ supplement: Supplement, locale: Locale = PulseLocale.current) -> String {
        guard supplement.days == .custom, !supplement.customWeekdays.isEmpty else { return SupplementLabels.days(supplement.days) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let symbols = calendar.shortStandaloneWeekdaySymbols
        return Weekday.allCases.filter(supplement.customWeekdays.contains).map { day in
            // The symbols start on Sunday, `Weekday` on Monday.
            let index = (day.index + 1) % 7
            return symbols.indices.contains(index) ? symbols[index] : day.rawValue
        }
        .joined(separator: ", ")
    }

    /// « environ 5 semaines », « environ 9 jours », « environ 1 jour »: how long the stock lasts at the planned pace. `nil` without
    /// a stock, or on « jours d'entraînement », whose pace is not known ahead.
    static func stockDurationText(_ supplement: Supplement) -> String? {
        guard let stock = supplement.stockDoses, stock >= 1 else { return nil }
        let perDay: Double
        switch supplement.days {
        case .everyDay: perDay = 1
        case .custom where !supplement.customWeekdays.isEmpty: perDay = Double(Set(supplement.customWeekdays).count) / 7
        case .custom, .trainingDays: return nil
        }
        let days = Int((stock / perDay).rounded(.down))
        if days >= 14 { return String(localized: "environ \(days / 7) semaines", bundle: .module) }
        return days == 1 ? String(localized: "environ 1 jour", bundle: .module)
            : String(localized: "environ \(days) jours", bundle: .module)
    }

    /// « Activé » or « Désactivé ».
    static func reminderText(_ isEnabled: Bool) -> String {
        isEnabled ? String(localized: "Activé", bundle: .module) : String(localized: "Désactivé", bundle: .module)
    }

    /// « Alerte à 7 doses »; `nil` without a threshold.
    static func thresholdText(_ supplement: Supplement) -> String? {
        guard let threshold = supplement.lowStockThreshold, threshold > 0 else { return nil }
        return String(localized: "Alerte à \(stockText(threshold))", bundle: .module)
    }

    /// « 18 jours pris sur 21 prévus », or « Pas encore de jour prévu ».
    static func regularityDetail(_ regularity: SupplementRegularity?) -> String {
        guard let regularity, regularity.dueDays > 0 else {
            return String(localized: "Pas encore de jour prévu", bundle: .module)
        }
        let taken = String(localized: "\(regularity.takenDays) jours pris", bundle: .module)
        let due = String(localized: "sur \(regularity.dueDays) prévus", bundle: .module)
        return "\(taken) \(due)"
    }

    /// « lun. 7 déc. »: the day of an intake.
    static func intakeDayText(_ date: Date, calendar: Calendar) -> String {
        date.formatted(dayStyle(.dateTime.weekday(.abbreviated).day().month(.abbreviated), calendar: calendar))
    }

    /// « 8:04 »: the time of an intake.
    static func time(of date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return SupplementText.time(minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    /// « lundi 7 décembre, 8 heures 4, 5 grammes »: an intake, spoken.
    static func intakeSpoken(_ intake: SupplementIntake, unit: DoseUnit, calendar: Calendar) -> String {
        let day = intake.takenAt.formatted(dayStyle(.dateTime.weekday(.wide).day().month(.wide), calendar: calendar))
        let parts = calendar.dateComponents([.hour, .minute], from: intake.takenAt)
        let clock = PulseSpoken.clock(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        return "\(day), \(clock), \(SupplementLabels.doseSpoken(intake.dose, unit: unit))"
    }

    /// The format of a day in the app's language, in the time zone and calendar of `calendar`.
    private static func dayStyle(_ style: Date.FormatStyle, calendar: Calendar) -> Date.FormatStyle {
        var style = style.locale(PulseLocale.current)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style
    }
}
