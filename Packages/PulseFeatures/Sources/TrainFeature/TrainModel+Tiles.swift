import Foundation
import PulseDomain
import PulseServices

extension TrainModel {
    /// The text of an empty « Mes routines » (`noRoutineText`): not before the first read, which does not know yet, nor when
    /// the read failed, the error is shown instead.
    var showsNoRoutine: Bool {
        hasLoaded && routines.isEmpty && errorMessage == nil
    }

    /// Under an empty « Mes routines »: with no active program, « Aucun programme actif pour l'instant. »; with an active
    /// program that has no routine yet, how to create one.
    var noRoutineText: String {
        program == nil ? String(localized: "Aucun programme actif pour l'instant.", bundle: .module)
            : String(localized: "Ton programme n'a encore aucune routine : « Nouvelle » en crée une.", bundle: .module)
    }

    /// The Strength tile: « Push · ajustée · ~ 55 min », « Repos · prochaine : Pull, mardi », « Course aujourd'hui »,
    /// « Aucun programme actif ».
    public var strengthSubtitle: String {
        strengthSubtitle(spoken: false)
    }

    /// The same line spoken in words, without « · » or « ~ »: « Push, ajustée, environ 55 minutes ».
    public var strengthSubtitleSpoken: String {
        strengthSubtitle(spoken: true)
    }

    private func strengthSubtitle(spoken: Bool) -> String {
        guard let today else { return String(localized: "Séance du jour", bundle: .module) }
        let separator = spoken ? ", " : " · "
        switch today.plannedDay {
        case .noProgram:
            return String(localized: "Aucun programme actif", bundle: .module)
        case .rest(let next):
            guard let next else { return String(localized: "Repos aujourd'hui", bundle: .module) }
            let when = daysUntil(next.weekday) == 1 ? String(localized: "demain", bundle: .module) : next.weekday.trainName
            return spoken ? String(localized: "Repos, prochaine : \(next.day.name), \(when)", bundle: .module)
                : String(localized: "Repos · prochaine : \(next.day.name), \(when)", bundle: .module)
        case .run:
            return String(localized: "Course aujourd'hui", bundle: .module)
        case .strength(let day):
            let active = today.activeDay ?? day
            let minutes = SessionSummary.make(day: active, directory: directory).estimatedMinutes
            let duration = spoken ? TrainText.approximateMinutes(minutes) : String(localized: "~ \(minutes) min", bundle: .module)
            var parts = [day.name]
            if today.status == .adjusted { parts.append(String(localized: "ajustée", bundle: .module)) }
            parts.append(duration)
            return parts.joined(separator: separator)
        }
    }

    /// Under a « Repos » title (Planning day card): « Prochaine séance : Pull, demain », « Prochaine séance : Pull, mardi »,
    /// or « Aucune autre séance prévue cette semaine. »; `nil` outside a rest day.
    public var restSubtitle: String? {
        guard case .rest(let next)? = today?.plannedDay else { return nil }
        guard let next else { return String(localized: "Aucune autre séance prévue cette semaine.", bundle: .module) }
        let when = daysUntil(next.weekday) == 1 ? String(localized: "demain", bundle: .module) : next.weekday.trainName
        return String(localized: "Prochaine séance : \(next.day.name), \(when)", bundle: .module)
    }

    /// The Run tile: « Sortie facile · aujourd'hui », « Fractionné · prévue demain », « Sortie longue · prévue samedi », and
    /// « prévue mercredi prochain » for the same-day run the following week. « Course du jour » before the first read,
    /// like « Séance du jour » on the Strength tile.
    public var runSubtitle: String {
        guard hasLoaded else { return String(localized: "Course du jour", bundle: .module) }
        guard let nextRun else { return String(localized: "Aucune course au programme", bundle: .module) }
        let title = nextRun.day.runType?.localizedName ?? nextRun.day.name
        let day = nextRun.weekday.trainName
        switch nextRunDaysAhead {
        case 0: return String(localized: "\(title) · aujourd'hui", bundle: .module)
        case 1: return String(localized: "\(title) · prévue demain", bundle: .module)
        case Weekday.allCases.count: return String(localized: "\(title) · prévue \(day) prochain", bundle: .module)
        default: return String(localized: "\(title) · prévue \(day)", bundle: .module)
        }
    }

    /// What the « Courir » button says to VoiceOver: the day's run or a free run, according to what `runLaunch()` starts.
    var runStartLabel: String {
        runLaunchIsPlanned
            ? String(localized: "Lancer la course du jour", bundle: .module)
            : String(localized: "Lancer une course libre", bundle: .module)
    }

    /// The number of days from today to `target`, from 0 to 6; `nil` before the first read.
    func daysUntil(_ target: Weekday) -> Int? {
        guard let weekday else { return nil }
        return (target.index - weekday.index + Weekday.allCases.count) % Weekday.allCases.count
    }
}
