import Foundation
import PulseDomain

/// La fenêtre d'une nuit et le filtre des intervalles qu'elle retient, partagés par `NightAggregator` (le score) et
/// `NightSleepBuilder` (l'écran Nuit) pour qu'ils ne divergent jamais.
enum NightWindow {
    /// Début de la fenêtre candidate de la nuit, en heures avant minuit du jour de réveil (18 h la veille).
    static let startHours = -6
    /// Fin de la fenêtre candidate, en heures après minuit (midi).
    static let endHours = 12

    /// Les intervalles endormis de la nuit de `day` (minuit local du jour de réveil) : ceux dont la fin tombe dans la fenêtre,
    /// et ceux qui prolongent ce sommeil après midi (travail de nuit : couché à 7 h, levé à 14 h). Un intervalle fini après
    /// midi continue la nuit quand il commence à moins de `NightSleepBuilder.blockGap` de la fin du sommeil déjà retenu ; sans
    /// aucun sommeil fini dans la fenêtre (un sommeil sans phases, en un seul intervalle), quand il commence dans la fenêtre.
    /// Il finit toujours avant la fenêtre de la nuit suivante : il n'appartient donc jamais à deux nuits, et une sieste
    /// commencée plus d'une heure après le réveil reste hors de la nuit.
    static func retainedAsleep(for day: Date, in sleep: [SleepInterval], calendar: Calendar) -> [SleepInterval] {
        let start = hours(startHours, from: day, calendar: calendar)
        let end = hours(endHours, from: day, calendar: calendar)
        let asleep = sleep.filter { $0.stage.isAsleep && $0.end > $0.start }
        let inWindow = asleep.filter { $0.end >= start && $0.end <= end }
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        let nextStart = hours(startHours, from: nextDay, calendar: calendar)
        var reached = inWindow.map(\.end).max()
        var continued: Set<Int> = []
        for (index, interval) in asleep.enumerated().sorted(by: { $0.element.start < $1.element.start })
        where interval.end > end && interval.end < nextStart {
            if let reached {
                guard interval.start <= reached.addingTimeInterval(NightSleepBuilder.blockGap) else { break }
            } else {
                guard interval.start >= start, interval.start < end else { continue }
            }
            continued.insert(index)
            reached = max(reached ?? interval.end, interval.end)
        }
        guard !continued.isEmpty else { return inWindow }
        // L'ordre reçu est gardé, comme avant.
        return asleep.enumerated().filter { ($0.element.end >= start && $0.element.end <= end) || continued.contains($0.offset) }
            .map(\.element)
    }

    static func hours(_ hours: Int, from date: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .hour, value: hours, to: date) ?? date.addingTimeInterval(Double(hours) * 3600)
    }
}
