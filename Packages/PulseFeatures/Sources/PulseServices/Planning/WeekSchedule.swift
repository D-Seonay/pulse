import Foundation
import PulseDomain

/// What a day of the dated week has become (spec M6 §4).
public enum PlanningDayState: Sendable, Equatable {
    /// A planned session was done, or a session took place on a rest day.
    case done
    /// A past day, planned, with no session that validates it.
    case missed
    /// A past day whose missed session was caught up on another day of the week (`CatchUp`).
    case caughtUp
    /// A session planned today or later.
    case planned
    case rest
    /// A rest day imposed by the profile.
    case mandatoryRest
    /// A day inside a training break chosen by the user (`TrainingBreak`), with no session that validates it: never missed.
    case paused
}

/// A day of the dated week: what was planned, what was done, and whether it was moved.
public struct PlanningDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var weekday: Weekday
    /// The session planned that day, after the moves.
    public var routine: RoutineDay?
    /// The dated week line of that day, if there is one.
    public var scheduled: ScheduledDay?
    /// The sessions done that day, oldest to most recent: finished strength sessions, runs and bikes.
    public var sessions: [WorkoutSession]
    public var isToday: Bool
    public var isPast: Bool
    public var state: PlanningDayState
    /// The training break covering this day, if any.
    public var pause: TrainingBreak?

    public init(date: Date, weekday: Weekday, routine: RoutineDay?, scheduled: ScheduledDay?, sessions: [WorkoutSession],
                isToday: Bool, isPast: Bool, state: PlanningDayState, pause: TrainingBreak? = nil) {
        self.date = date
        self.weekday = weekday
        self.routine = routine
        self.scheduled = scheduled
        self.sessions = sessions
        self.isToday = isToday
        self.isPast = isPast
        self.state = state
        self.pause = pause
    }

    public var id: Date { date }

    /// The origin date of a moved session.
    public var movedFrom: Date? {
        scheduled?.movedFromDate
    }

    /// A day of today or later, not validated yet, can swap its session with another (spec M6 §4).
    /// A day inside a training break is not: nothing is swapped or caught up into a break.
    public var isMovable: Bool {
        !isPast && state != .done && state != .paused
    }
}

/// What is needed to say what a day has become: the active program, the dated week lines, the sessions and the mandatory
/// rest days.
public struct ScheduleContext: Sendable {
    public var program: Program?
    public var overrides: [ScheduledDay]
    public var sessions: [WorkoutSession]
    public var restWeekdays: [Weekday]
    public var calendar: Calendar
    /// The start times of the other Apple Health workouts (`HealthActivities`), for the month grid.
    public var activities: [Date]
    /// The user's training breaks (`UserProfile.trainingBreaks`): their days are paused, never missed.
    public var breaks: [TrainingBreak]

    public init(program: Program?, overrides: [ScheduledDay] = [], sessions: [WorkoutSession] = [], restWeekdays: [Weekday] = [],
                calendar: Calendar, activities: [Date] = [], breaks: [TrainingBreak] = []) {
        self.program = program
        self.overrides = overrides
        self.sessions = sessions
        self.restWeekdays = restWeekdays
        self.calendar = calendar
        self.activities = activities
        self.breaks = breaks
    }
}

/// Builds the dated week: the program's template week, the `ScheduledDay` lines that replace it, and the sessions that
/// validate each day.
public enum WeekSchedule {
    /// The Monday of the week of `date`, at midnight.
    public static func weekStart(of date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: -Weekday(date: day, calendar: calendar).index, to: day) ?? day
    }

    /// The 7 days of the week starting on Monday `weekStart`.
    public static func days(weekStart: Date, context: ScheduleContext, now: Date) -> [PlanningDay] {
        let calendar = context.calendar
        let today = calendar.startOfDay(for: now)
        return (0..<Weekday.allCases.count).compactMap { offset -> PlanningDay? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: weekStart)) else { return nil }
            return day(on: date, context: context, today: today)
        }
    }

    /// The day `date` (at midnight) of the dated week.
    public static func day(on date: Date, context: ScheduleContext, today: Date) -> PlanningDay {
        let calendar = context.calendar
        let program = context.program
        let overrides = context.overrides
        let weekday = Weekday(date: date, calendar: calendar)
        let routine = program.flatMap { TodayPlanner.routineDay(of: $0, on: date, calendar: calendar, overrides: overrides) }
        let scheduled = program.flatMap { TodayPlanner.override(on: date, for: $0, calendar: calendar, in: overrides) }
        let done = context.sessions.filter { calendar.isDate($0.startedAt, inSameDayAs: date) && shows($0) }
        let isPast = date < today
        let pause = context.breaks.covering(date, calendar: calendar)
        let state: PlanningDayState
        if let routine {
            if done.contains(where: { validates($0, routine) }) {
                state = .done
            } else if CatchUp.isCaughtUp(scheduled) {
                state = .caughtUp
            } else if pause != nil {
                state = .paused
            } else {
                state = isPast ? .missed : .planned
            }
        } else if !done.isEmpty {
            state = .done
        } else if pause != nil {
            state = .paused
        } else {
            state = context.restWeekdays.contains(weekday) ? .mandatoryRest : .rest
        }
        return PlanningDay(date: date, weekday: weekday, routine: routine, scheduled: scheduled, sessions: done,
                           isToday: calendar.isDate(date, inSameDayAs: today), isPast: isPast, state: state, pause: pause)
    }

    /// A finished strength session, a run or a bike: never a session in progress or abandoned.
    static func shows(_ session: WorkoutSession) -> Bool {
        session.status == .completed
    }

    /// A finished strength session validates a strength day, whatever its routine; a run validates a run day (spec M6 §4).
    static func validates(_ session: WorkoutSession, _ routine: RoutineDay) -> Bool {
        switch routine.kind {
        case .strength: session.kind == .strength
        case .run: session.kind == .run
        }
    }
}
