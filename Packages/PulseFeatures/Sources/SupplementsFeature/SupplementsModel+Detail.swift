import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// La fiche d'un complément : ce qui se lit dessus, relu dans l'aperçu du jour, et son historique sur 30 jours.
extension SupplementsModel {
    /// Le complément non archivé, à jour ; `nil` s'il a été archivé ou n'existe plus.
    public func supplement(id: UUID) -> Supplement? {
        overview.supplements.first { $0.id == id }
    }

    /// L'historique du complément sur 30 jours ; `nil` quand la lecture échoue (la fiche garde alors le précédent).
    public func history(for id: UUID) async -> SupplementHistory? {
        try? await environment.service.history(supplementID: id)
    }

    // MARK: - Textes

    /// « Pris à 8:04 », « Prévu à 8:00 », « Prévu après la séance », ou « Pas prévu aujourd'hui ».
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

    /// « Heure fixe · 8:00 », « Au coucher · 22:30 », « Avant la séance », « Après la séance » : le moment de prise. L'heure du
    /// coucher est celle du jour quand il est dû (elle suit les nuits), sinon son heure fixe.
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

    /// « Tous les jours », « Jours d'entraînement », ou les jours choisis en court : « lun., mer., ven. ».
    static func daysText(_ supplement: Supplement, locale: Locale = PulseLocale.current) -> String {
        guard supplement.days == .custom, !supplement.customWeekdays.isEmpty else { return SupplementLabels.days(supplement.days) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let symbols = calendar.shortStandaloneWeekdaySymbols
        return Weekday.allCases.filter(supplement.customWeekdays.contains).map { day in
            // Les symboles commencent au dimanche, `Weekday` au lundi.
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

    /// « Activé » ou « Désactivé ».
    static func reminderText(_ isEnabled: Bool) -> String {
        isEnabled ? String(localized: "Activé", bundle: .module) : String(localized: "Désactivé", bundle: .module)
    }

    /// « Alerte à 7 doses » ; `nil` sans seuil.
    static func thresholdText(_ supplement: Supplement) -> String? {
        guard let threshold = supplement.lowStockThreshold, threshold > 0 else { return nil }
        return String(localized: "Alerte à \(stockText(threshold))", bundle: .module)
    }

    /// « 18 jours pris sur 21 prévus », ou « Pas encore de jour prévu ».
    static func regularityDetail(_ regularity: SupplementRegularity?) -> String {
        guard let regularity, regularity.dueDays > 0 else {
            return String(localized: "Pas encore de jour prévu", bundle: .module)
        }
        let taken = String(localized: "\(regularity.takenDays) jours pris", bundle: .module)
        let due = String(localized: "sur \(regularity.dueDays) prévus", bundle: .module)
        return "\(taken) \(due)"
    }

    /// « lun. 7 déc. » : le jour d'une prise.
    static func intakeDayText(_ date: Date, calendar: Calendar) -> String {
        date.formatted(dayStyle(.dateTime.weekday(.abbreviated).day().month(.abbreviated), calendar: calendar))
    }

    /// « 8:04 » : l'heure d'une prise.
    static func time(of date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return SupplementText.time(minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    /// « lundi 7 décembre, 8 heures 4, 5 grammes » : une prise dite.
    static func intakeSpoken(_ intake: SupplementIntake, unit: DoseUnit, calendar: Calendar) -> String {
        let day = intake.takenAt.formatted(dayStyle(.dateTime.weekday(.wide).day().month(.wide), calendar: calendar))
        let parts = calendar.dateComponents([.hour, .minute], from: intake.takenAt)
        let clock = PulseSpoken.clock(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        return "\(day), \(clock), \(SupplementLabels.doseSpoken(intake.dose, unit: unit))"
    }

    /// Le format d'un jour dans la langue de l'app, au fuseau et au calendrier de `calendar`.
    private static func dayStyle(_ style: Date.FormatStyle, calendar: Calendar) -> Date.FormatStyle {
        var style = style.locale(PulseLocale.current)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style
    }
}
