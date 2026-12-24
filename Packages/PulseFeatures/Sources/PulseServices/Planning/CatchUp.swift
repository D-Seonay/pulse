import Foundation
import PulseDomain

/// A day where a missed session can be caught up.
public struct CatchUpTarget: Sendable, Equatable, Identifiable {
    public var day: PlanningDay
    /// The session planned that day, which the catch-up replaces; `nil` on a rest day.
    public var replaces: RoutineDay?
    /// The first upcoming rest day: the catch-up takes the place of no session there.
    public var isRecommended: Bool

    public init(day: PlanningDay, replaces: RoutineDay?, isRecommended: Bool) {
        self.day = day
        self.replaces = replaces
        self.isRecommended = isRecommended
    }

    public var id: Date { day.id }
}

/// The Today tab question the day after a missed session: do yesterday's session today, or keep the planned one.
public struct CatchUpOffer: Sendable, Equatable {
    /// Yesterday, at midnight.
    public var missedDate: Date
    /// The missed session.
    public var missed: RoutineDay
    /// Today, at midnight: the day the missed session would be caught up.
    public var today: Date
    /// The session planned today, which the catch-up replaces; `nil` on a rest day.
    public var replaces: RoutineDay?

    public init(missedDate: Date, missed: RoutineDay, today: Date, replaces: RoutineDay?) {
        self.missedDate = missedDate
        self.missed = missed
        self.today = today
        self.replaces = replaces
    }
}

/// Catching up a missed session of the current week on an upcoming day of the same week.
///
/// The target day gets a `.user` line carrying the missed session, its origin in `movedFromDate`. The missed day keeps its
/// session in a `.user` line with `.skipped` status: that is what shows it as « Rattrapée ». The other days do not move, the
/// template week resumes after the catch-up, and « Rétablir la semaine type » erases both lines.
public enum CatchUp {
    /// A past day, planned, with no session that validates it, and not caught up yet.
    public static func canCatchUp(_ day: PlanningDay) -> Bool {
        day.state == .missed && day.isPast && day.routine != nil
    }

    /// The days of `week` where `source` can be caught up: today or later, not validated yet, excluding mandatory rests; rest
    /// days first, then days already loaded, each in week order.
    public static func targets(for source: PlanningDay, in week: [PlanningDay]) -> [CatchUpTarget] {
        guard canCatchUp(source) else { return [] }
        let open = week.filter { $0.date > source.date && $0.isMovable && $0.state != .mandatoryRest }
            .sorted { $0.date < $1.date }
        let rest = open.filter { $0.routine == nil }
        let loaded = open.filter { $0.routine != nil }
        return rest.enumerated().map { index, day in CatchUpTarget(day: day, replaces: nil, isRecommended: index == 0) }
            + loaded.map { CatchUpTarget(day: $0, replaces: $0.routine, isRecommended: false) }
    }

    /// The two lines a catch-up writes: the session of `source` on `target`, and `source` marked as caught up. They build on the
    /// existing lines of those days; the line of `source` loses the link of a swap or move that had brought it there. A run that
    /// the heavy legs rule had made easy is caught up as the program planned it: the easy outing only held for the missed day,
    /// and the line has no field to keep it.
    public static func lines(source: PlanningDay, target: PlanningDay, programID: UUID, now: Date)
        -> (source: ScheduledDay, target: ScheduledDay) {
        let routine = source.routine
        let kind = PlanningService.kind(of: routine)
        let title = routine?.name ?? ""
        var caughtUp = source.scheduled ?? ScheduledDay(date: source.date, title: title, kind: kind, status: .skipped,
                                                        createdAt: now, updatedAt: now)
        caughtUp.programID = programID
        caughtUp.routineDayID = routine?.id
        caughtUp.title = title
        caughtUp.kind = kind
        caughtUp.status = .skipped
        caughtUp.movedFromDate = nil
        caughtUp.moveReason = .user
        caughtUp.moveReasonText = nil
        caughtUp.updatedAt = now
        var moved = target.scheduled ?? ScheduledDay(date: target.date, title: title, kind: kind, status: .planned,
                                                     createdAt: now, updatedAt: now)
        moved.programID = programID
        moved.routineDayID = routine?.id
        moved.title = title
        moved.kind = kind
        moved.status = .planned
        moved.movedFromDate = source.date
        moved.moveReason = .user
        moved.moveReasonText = nil
        moved.updatedAt = now
        return (caughtUp, moved)
    }

    /// True for the line of a day whose session was caught up on another day.
    public static func isCaughtUp(_ line: ScheduledDay?) -> Bool {
        line?.status == .skipped && line?.moveReason == .user
    }
}
