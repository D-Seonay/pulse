import Foundation
import PulseDomain
import PulseServices

/// Le bloc du programme actif vu par le Planning (#247) : la semaine en cours et la décharge à venir.
public struct PlanningBlock: Equatable, Sendable {
    /// « Semaine 3 / 6 · Accumulation », « Bloc de 6 semaines à partir du 14 décembre », « Bloc de 6 semaines terminé ».
    public var title: String
    public var titleSpoken: String
    /// La décharge prévue : « Décharge prévue la semaine du 12 janvier », « Décharge prévue cette semaine… » ; nul une fois
    /// le bloc fini.
    public var detail: String?
    public var weeks: Int
    /// La semaine en cours (à partir de 1) ; 0 avant le début, `weeks + 1` après la fin.
    public var current: Int
}

extension PlanningModel {
    /// Le bloc du programme actif, relu avec la semaine ; `nil` sans bloc ou pour un bloc illisible.
    public var block: PlanningBlock? {
        guard let overview, let block = overview.program?.block else { return nil }
        let calendar = environment.calendar
        let now = environment.now()
        let deload = BlockSchedule.upcomingDeload(block: block, profile: overview.profile, now: now, calendar: calendar)
        switch block.position(on: now, calendar: calendar) {
        case .running(let week):
            return PlanningBlock(title: BlockText.weekLine(week), titleSpoken: BlockText.weekLineSpoken(week),
                                 detail: deload.map { deloadText($0, current: week) }, weeks: block.weeks, current: week.number)
        case .upcoming(let start):
            let day = environment.text(of: start) { $0.day().month(.wide) }
            let title = String(localized: "Bloc de \(block.weeks) semaines à partir du \(day)", bundle: .module)
            return PlanningBlock(title: title, titleSpoken: title, detail: deload.map { deloadText($0, current: nil) },
                                 weeks: block.weeks, current: 0)
        case .finished:
            let title = String(localized: "Bloc de \(block.weeks) semaines terminé", bundle: .module)
            return PlanningBlock(title: title, titleSpoken: title,
                                 detail: String(localized: "Relance-le depuis l'accueil ou depuis ton programme.", bundle: .module),
                                 weeks: block.weeks, current: block.weeks + 1)
        case nil:
            return nil
        }
    }

    /// La décharge prévue, annoncée depuis la semaine en cours (`current`, nul avant le début du bloc).
    private func deloadText(_ deload: BlockToday, current: BlockWeek?) -> String {
        if deload.plannedDeloadSkipped {
            return String(localized: "Décharge prévue remplacée par ta décharge anticipée : la dernière semaine reste normale.",
                          bundle: .module)
        }
        if current?.number == deload.week.number {
            return String(localized: "Décharge prévue cette semaine : volume −40 %, charges −10 %.", bundle: .module)
        }
        if let current, deload.week.number - current.number == 1 {
            return String(localized: "Décharge prévue la semaine prochaine.", bundle: .module)
        }
        let day = environment.text(of: deload.week.start) { $0.day().month(.wide) }
        return String(localized: "Décharge prévue la semaine du \(day).", bundle: .module)
    }
}
