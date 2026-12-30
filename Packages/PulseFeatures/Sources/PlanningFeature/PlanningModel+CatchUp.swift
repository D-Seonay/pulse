import Foundation
import PulseDomain
import PulseServices

extension PlanningModel {
    /// True for a missed past day of the week that has at least one day to catch up on.
    public func canCatchUp(_ day: PlanningDay) -> Bool {
        !catchUpTargets(for: day).isEmpty
    }

    /// The days to catch up `day` on: the upcoming rest days first, then the days already loaded.
    public func catchUpTargets(for day: PlanningDay) -> [CatchUpTarget] {
        CatchUp.targets(for: day, in: days)
    }

    /// Catches up the session of `day` on `target`, then reads the week again.
    public func catchUp(_ day: PlanningDay, on target: CatchUpTarget) async {
        do {
            try await environment.service.catchUp(day.date, on: target.day.date)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu rattraper cette séance.", bundle: .module)
        }
        catchingUp = nil
        await reloadKeepingActionError()
    }

    /// « Samedi · Repos (conseillé) », « Jeudi · remplace Endurance ».
    public func catchUpLabel(of target: CatchUpTarget) -> String {
        let weekday = weekdayName(target.day.date).capitalized
        if let replaced = target.replaces {
            return String(localized: "\(weekday) · remplace \(replaced.name)", bundle: .module)
        }
        return target.isRecommended
            ? String(localized: "\(weekday) · Repos (conseillé)", bundle: .module)
            : String(localized: "\(weekday) · Repos", bundle: .module)
    }

    /// « Rattrapée samedi », or « Rattrapée » if the catch-up day is no longer in the week.
    func caughtUpDetail(of day: PlanningDay) -> String {
        let target = days.first { other in
            other.date > day.date && other.movedFrom.map { environment.calendar.isDate($0, inSameDayAs: day.date) } ?? false
        }
        guard let target else { return String(localized: "Rattrapée", bundle: .module) }
        return String(localized: "Rattrapée \(weekdayName(target.date))", bundle: .module)
    }

    /// True if the day `date` of the week is a missed day that was caught up.
    func isCaughtUp(_ date: Date) -> Bool {
        days.first { environment.calendar.isDate($0.date, inSameDayAs: date) }?.state == .caughtUp
    }
}
