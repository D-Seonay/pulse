import Foundation
import PulseDomain
import PulseServices

/// The block of the active program as seen by Planning (#247): the current week and the upcoming deload.
public struct PlanningBlock: Equatable, Sendable {
    /// « Semaine 3 / 6 · Accumulation », « Bloc de 6 semaines à partir du 14 décembre », « Bloc de 6 semaines terminé ».
    public var title: String
    public var titleSpoken: String
    /// The planned deload: « Décharge prévue la semaine du 12 janvier », « Décharge prévue cette semaine… »; nil once
    /// the block is finished.
    public var detail: String?
    public var weeks: Int
    /// The current week (starting at 1); 0 before the start, `weeks + 1` after the end.
    public var current: Int
}

extension PlanningModel {
    /// The block of the active program, read again with the week; `nil` without a block or for an unreadable block.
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

    /// The planned deload, announced from the current week (`current`, nil before the block starts).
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
