import Foundation
import PulseDomain

/// The words for a training break, shared by the Planning tab and the Today screen.
public enum TrainingBreakText {
    /// « Vacances », « Malade », « Perso ».
    public static func name(of reason: TrainingBreakReason) -> String {
        switch reason {
        case .vacation: String(localized: "Vacances", bundle: .module)
        case .illness: String(localized: "Malade", bundle: .module)
        case .personal: String(localized: "Perso", bundle: .module)
        }
    }

    /// The SF Symbol of a reason.
    public static func icon(of reason: TrainingBreakReason) -> String {
        switch reason {
        case .vacation: "sun.max"
        case .illness: "bed.double"
        case .personal: "leaf"
        }
    }

    /// « Pause · Vacances »: a paused day in the week list.
    public static func dayDetail(of reason: TrainingBreakReason) -> String {
        String(localized: "Pause · \(name(of: reason))", bundle: .module)
    }

    /// « Pause, vacances »: the same, read by VoiceOver.
    public static func spokenDayDetail(of reason: TrainingBreakReason) -> String {
        String(localized: "Pause, \(name(of: reason))", bundle: .module)
    }

    /// « Jusqu'à dimanche 28 décembre », « Du lundi 5 janvier au dimanche 11 janvier » for a break that has not started yet,
    /// « Dernier jour aujourd'hui » on its last day.
    public static func span(of pause: TrainingBreak, now: Date, calendar: Calendar) -> String {
        let today = calendar.startOfDay(for: now)
        let last = calendar.startOfDay(for: pause.lastDay)
        if calendar.startOfDay(for: pause.firstDay) > today {
            let first = dayText(pause.firstDay, calendar: calendar)
            return String(localized: "Du \(first) au \(dayText(pause.lastDay, calendar: calendar))", bundle: .module)
        }
        if last == today { return String(localized: "Dernier jour aujourd'hui", bundle: .module) }
        return String(localized: "Jusqu'à \(dayText(pause.lastDay, calendar: calendar))", bundle: .module)
    }

    /// What a break changes, said under the choice of reason.
    public static func explanation(of reason: TrainingBreakReason) -> String {
        let base = String(
            localized: "Tes séances prévues ne comptent pas comme manquées et ta série « d'affilée » reste gelée jusqu'à ton retour.",
            bundle: .module)
        guard reason == .illness else { return base }
        let comeback = String(
            localized: "Au retour, la première séance de chaque exercice part plus léger (−10 %), le temps de reprendre le rythme.",
            bundle: .module)
        return base + " " + comeback
    }

    /// « dimanche 28 décembre ».
    public static func dayText(_ date: Date, calendar: Calendar) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: PulseLocale.current, calendar: calendar,
                                     timeZone: calendar.timeZone)
        return date.formatted(style.weekday(.wide).day().month(.wide))
    }
}
