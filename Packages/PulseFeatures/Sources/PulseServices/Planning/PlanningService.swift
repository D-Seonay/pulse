import Foundation
import PulseDomain

/// What prevents a move.
public enum PlanningError: Error, Equatable, Sendable {
    /// No active program: there is nothing to move.
    case noProgram
    /// One of the two days is past, validated, outside the other's week, or both days are empty.
    case notMovable
    /// No profile yet: there is nowhere to keep a training break.
    case noProfile
}

/// The current week, the streak and the program read together for the Planning tab.
public struct PlanningOverview: Sendable, Equatable {
    public var profile: UserProfile?
    public var program: Program?
    public var days: [PlanningDay]
    public var streak: StreakSummary
    /// True when a user move exists in the week: « Rétablir la semaine type » is shown.
    public var hasUserMoves: Bool
    /// The first known day of activity (end of the onboarding or first session): the oldest month that can be opened.
    public var historyStart: Date?
    /// The start of the history for the load ratio (`TrainingLoad.historyStart`), read from the same sessions.
    public var loadHistoryStart: Date?

    public init(profile: UserProfile?, program: Program?, days: [PlanningDay], streak: StreakSummary, hasUserMoves: Bool,
                historyStart: Date?, loadHistoryStart: Date? = nil) {
        self.profile = profile
        self.program = program
        self.days = days
        self.streak = streak
        self.hasUserMoves = hasUserMoves
        self.historyStart = historyStart
        self.loadHistoryStart = loadHistoryStart
    }
}

/// The only path to the dated week (spec M6 §4 to §6): reading it, swapping two days in it, restoring it, and deriving the
/// streak and the month from it.
public struct PlanningService: Sendable {
    let profiles: any ProfileRepository
    let programs: any ProgramRepository
    let workouts: any WorkoutRepository
    let scheduledDays: any ScheduledDayRepository
    let calendar: Calendar
    let now: @Sendable () -> Date
    /// The queue of dated week writes (swap, rule refusal, restore). The day run that receives this service goes through the same
    /// queue: a move and the anti-interference rules no longer overwrite each other.
    let writes = SerialTaskQueue()
    /// The other Apple Health workouts: the month's neutral icon and the widgets' load; without them, only sessions.
    let activities: HealthActivities?

    public init(profiles: any ProfileRepository, programs: any ProgramRepository, workouts: any WorkoutRepository,
                scheduledDays: any ScheduledDayRepository, calendar: Calendar, now: @escaping @Sendable () -> Date,
                activities: HealthActivities? = nil) {
        self.activities = activities
        self.profiles = profiles
        self.programs = programs
        self.workouts = workouts
        self.scheduledDays = scheduledDays
        self.calendar = calendar
        self.now = now
    }

    /// The current week and the streak. The streak goes back as far as the history, but reads only the sessions' header (#214);
    /// only the week's sessions, which the screen shows, are read with their sets.
    public func overview() async throws -> PlanningOverview {
        let now = now()
        let (profile, program) = try await profileAndProgram()
        let weekStart = WeekSchedule.weekStart(of: now, calendar: calendar)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? now
        let overrides = try await scheduledDays.days(from: weekStart, to: weekEnd)
        let sessions = try await workouts.sessionHeaders(from: .distantPast, to: weekEnd)
        let historyStart = ([profile?.onboardingCompletedAt] + [sessions.first?.startedAt]).compactMap { $0 }.min()
        let week = try await workouts.sessions(from: weekStart, to: weekEnd)
        let context = ScheduleContext(program: program, overrides: overrides, sessions: week,
                                      restWeekdays: profile?.restWeekdays ?? [], calendar: calendar,
                                      breaks: profile?.trainingBreaks ?? [])
        let days = WeekSchedule.days(weekStart: weekStart, context: context, now: now)
        let streak = WeekStreak.summary(sessions: sessions, target: WeekStreak.target(program: program, profile: profile),
                                        historyStart: historyStart, now: now, calendar: calendar,
                                        breaks: profile?.trainingBreaks ?? [])
        let moved = program.map { program in overrides.contains { $0.moveReason == .user && ($0.programID ?? program.id) == program.id } }
        let loadStart = TrainingLoad.historyStart(sessions: sessions, onboardingCompletedAt: profile?.onboardingCompletedAt)
        return PlanningOverview(profile: profile, program: program, days: days, streak: streak, hasUserMoves: moved ?? false,
                                historyStart: historyStart, loadHistoryStart: loadStart)
    }

    /// The grid of the month of `month`.
    public func month(_ month: Date) async throws -> MonthGrid {
        let range = MonthCalendar.visibleRange(of: month, calendar: calendar)
        let (profile, program) = try await profileAndProgram()
        let overrides = try await scheduledDays.days(from: range.start, to: range.end)
        let sessions = try await workouts.sessions(from: range.start, to: range.end)
        let activities = await activities?.starts(from: range.start, to: range.end) ?? []
        let context = ScheduleContext(program: program, overrides: overrides, sessions: sessions, calendar: calendar,
                                      activities: activities, breaks: profile?.trainingBreaks ?? [])
        return MonthCalendar.grid(month: month, context: context, now: now())
    }

    /// The dated week lines between `from` and `to`, for `TodayPlanner`.
    public func overrides(from: Date, to: Date) async throws -> [ScheduledDay] {
        try await scheduledDays.days(from: from, to: to)
    }

    /// Swaps the planned sessions of two days of the current week, today or later and not validated (spec M6 §4). A day that
    /// gets its template week session back loses its line.
    public func swap(_ first: Date, _ second: Date) async throws {
        try await writes.run { try await self.swapInQueue(first, second) }
    }

    /// Deletes the user's moves in the current week.
    public func restoreWeek() async throws {
        try await writes.run {
            let now = self.now()
            let weekStart = WeekSchedule.weekStart(of: now, calendar: self.calendar)
            let weekEnd = self.calendar.date(byAdding: .day, value: 7, to: weekStart) ?? now
            for day in try await self.scheduledDays.days(from: weekStart, to: weekEnd) where day.moveReason == .user {
                try await self.scheduledDays.delete(id: day.id)
            }
        }
    }

    // MARK: - Internal

    private func swapInQueue(_ first: Date, _ second: Date) async throws {
        let now = now()
        let (profile, program) = try await profileAndProgram()
        guard let program else { throw PlanningError.noProgram }
        let weekStart = WeekSchedule.weekStart(of: now, calendar: calendar)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? now
        let overrides = try await scheduledDays.days(from: weekStart, to: weekEnd)
        let sessions = try await workouts.sessions(from: weekStart, to: weekEnd)
        let today = calendar.startOfDay(for: now)
        let context = ScheduleContext(program: program, overrides: overrides, sessions: sessions,
                                      restWeekdays: profile?.restWeekdays ?? [], calendar: calendar,
                                      breaks: profile?.trainingBreaks ?? [])
        let days = [first, second].map { WeekSchedule.day(on: calendar.startOfDay(for: $0), context: context, today: today) }
        guard days[0].date != days[1].date, days.allSatisfy({ $0.isMovable && $0.date >= weekStart && $0.date < weekEnd }),
              days.contains(where: { $0.routine != nil }) else { throw PlanningError.notMovable }
        let touchesRules = try await adoptRuleMoves(touching: days, in: overrides, today: today, now: now)
        try await place(days[1].routine, from: days[1], on: days[0], program: program, keepsLine: touchesRules, now: now)
        try await place(days[0].routine, from: days[0], on: days[1], program: program, keepsLine: touchesRules, now: now)
    }

    func profileAndProgram() async throws -> (UserProfile?, Program?) {
        let profile = try await profiles.load()
        guard let id = profile?.activeProgramID else { return (profile, nil) }
        return (profile, try await programs.program(id: id))
    }

    // swiftlint:disable function_parameter_count
    /// Puts `routine`, coming from day `origin`, on day `target`: updates its line, creates one, or deletes it when the template
    /// week already plans `routine` that day. `keepsLine` keeps a `.user` line even in that case: after a swap that undoes a
    /// rule move, the rule must not redo it on the next run.
    private func place(_ routine: RoutineDay?, from origin: PlanningDay, on target: PlanningDay, program: Program, keepsLine: Bool,
                       now: Date) async throws {
        let template = TodayPlanner.routineDay(of: program, on: target.weekday)
        if routine?.id == template?.id, !keepsLine {
            if let existing = target.scheduled { try await scheduledDays.delete(id: existing.id) }
            return
        }
        let kind = Self.kind(of: routine)
        var line = target.scheduled ?? ScheduledDay(date: target.date, programID: program.id, title: "", kind: kind, status: .planned,
                                                    createdAt: now, updatedAt: now)
        line.programID = program.id
        line.routineDayID = routine?.id
        line.title = routine?.name ?? String(localized: "Repos", bundle: .module)
        line.kind = kind
        line.status = .planned
        line.movedFromDate = routine == nil ? nil : (origin.movedFrom ?? origin.date)
        line.moveReason = .user
        line.moveReasonText = nil
        line.updatedAt = now
        try await scheduledDays.save(line)
    }
    // swiftlint:enable function_parameter_count
}
