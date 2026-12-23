import Foundation
import PulseDomain

extension PlanningService {
    /// Declines what a rule placed on `date` (spec M6 §9): the day, and the other day of a move, return to the template week
    /// through a `.user` line, which the rules no longer touch.
    public func keepPlanned(_ date: Date) async throws {
        try await writes.run { try await self.keepPlannedInQueue(date) }
    }

    private func keepPlannedInQueue(_ date: Date) async throws {
        let now = now()
        let (profile, program) = try await profileAndProgram()
        guard let program else { throw PlanningError.noProgram }
        let weekStart = WeekSchedule.weekStart(of: now, calendar: calendar)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? now
        let today = calendar.startOfDay(for: now)
        let overrides = try await scheduledDays.days(from: weekStart, to: weekEnd)
        let context = ScheduleContext(program: program, overrides: overrides,
                                      sessions: try await workouts.sessions(from: weekStart, to: weekEnd),
                                      restWeekdays: profile?.restWeekdays ?? [], calendar: calendar,
                                      breaks: profile?.trainingBreaks ?? [])
        let day = WeekSchedule.day(on: calendar.startOfDay(for: date), context: context, today: today)
        guard let line = day.scheduled, AntiInterference.isRule(line) else { throw PlanningError.notMovable }
        let partners = ruleMovePartners(of: line, in: overrides)
        guard day.isMovable else { throw PlanningError.notMovable }
        // The other day of a move, if it is past or done, stays as it is: we keep only the days that can still change.
        let days = [day] + partners.map { WeekSchedule.day(on: calendar.startOfDay(for: $0.date), context: context, today: today) }
            .filter(\.isMovable)
        for target in days {
            guard var kept = target.scheduled else { continue }
            let routine = TodayPlanner.routineDay(of: program, on: target.weekday)
            kept.routineDayID = routine?.id
            kept.title = routine?.name ?? String(localized: "Repos", bundle: .module)
            kept.kind = Self.kind(of: routine)
            kept.movedFromDate = nil
            kept.moveReason = .user
            kept.moveReasonText = nil
            kept.updatedAt = now
            try await scheduledDays.save(kept)
        }
    }

    /// Before a swap, the rule moves that touch the swapped days go to the user, as they are: otherwise the rule would recompute
    /// the other day of a move, and the run would appear twice. Returns true if one of the swapped days carried a rule line.
    @discardableResult
    func adoptRuleMoves(touching days: [PlanningDay], in overrides: [ScheduledDay], today: Date, now: Date) async throws -> Bool {
        let lines = days.compactMap(\.scheduled).filter(AntiInterference.isRule)
        let partners = lines.flatMap { ruleMovePartners(of: $0, in: overrides) }
        for var partner in partners where partner.date >= today && !lines.contains(where: { $0.id == partner.id }) {
            partner.moveReason = .user
            partner.moveReasonText = nil
            partner.updatedAt = now
            try await scheduledDays.save(partner)
        }
        return !lines.isEmpty
    }

    /// The other day of a rule move: the origin day of a moved run, or the day the run that left this day went to.
    private func ruleMovePartners(of line: ScheduledDay, in overrides: [ScheduledDay]) -> [ScheduledDay] {
        overrides.filter { other in
            guard other.id != line.id, AntiInterference.isRule(other), other.moveReason == line.moveReason else { return false }
            if let origin = line.movedFromDate, calendar.isDate(other.date, inSameDayAs: origin) { return true }
            return other.movedFromDate.map { calendar.isDate($0, inSameDayAs: line.date) } ?? false
        }
    }

    static func kind(of routine: RoutineDay?) -> ScheduledDayKind {
        switch routine?.kind {
        case .strength: .strength
        case .run: .run
        case nil: .rest
        }
    }
}
