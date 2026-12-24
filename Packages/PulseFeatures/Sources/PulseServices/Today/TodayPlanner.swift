import Foundation
import PulseDomain

/// An upcoming session: the routine day and the weekday it falls on.
public struct NextSession: Sendable, Equatable {
    public var day: RoutineDay
    public var weekday: Weekday

    public init(day: RoutineDay, weekday: Weekday) {
        self.day = day
        self.weekday = weekday
    }
}

/// What the active program plans for a given date.
public enum PlannedDay: Sendable, Equatable {
    case noProgram
    case rest(next: NextSession?)
    case strength(RoutineDay)
    case run(RoutineDay)
}

/// Reads the active program's dated week to say what is planned on a given day: a `ScheduledDay` row for that day replaces
/// the template week (spec M6 §4).
public enum TodayPlanner {
    public static func plan(program: Program?, on date: Date, calendar: Calendar, overrides: [ScheduledDay] = []) -> PlannedDay {
        guard let program else { return .noProgram }
        if let day = routineDay(of: program, on: date, calendar: calendar, overrides: overrides) {
            return day.kind == .run ? .run(day) : .strength(day)
        }
        return .rest(next: nextSession(in: program, after: date, calendar: calendar, overrides: overrides))
    }

    /// The routine day planned at `date`: the one in the day's row if it exists (none for a rest), otherwise the one in the
    /// template week. A row from another program is ignored. A run made easy by the heavy legs rule goes back to an easy run
    /// (spec M6 §9).
    public static func routineDay(of program: Program, on date: Date, calendar: Calendar, overrides: [ScheduledDay]) -> RoutineDay? {
        if let override = override(on: date, for: program, calendar: calendar, in: overrides) {
            guard override.kind != .rest, let id = override.routineDayID,
                  var day = program.days.first(where: { $0.id == id }) else { return nil }
            if AntiInterference.isEasedRun(override), day.kind == .run {
                day.runType = .easy
            }
            return day
        }
        return routineDay(of: program, on: Weekday(date: date, calendar: calendar))
    }

    /// The dated week row that applies to `date` and `program`.
    public static func override(on date: Date, for program: Program, calendar: Calendar, in overrides: [ScheduledDay]) -> ScheduledDay? {
        overrides.last { calendar.isDate($0.date, inSameDayAs: date) && ($0.programID == nil || $0.programID == program.id) }
    }

    /// The template week's routine day for `weekday`.
    public static func routineDay(of program: Program, on weekday: Weekday) -> RoutineDay? {
        guard program.weekLayout.indices.contains(weekday.index), let id = program.weekLayout[weekday.index] else { return nil }
        return program.days.first { $0.id == id }
    }

    /// The first session planned in the 7 days after `date`.
    private static func nextSession(in program: Program, after date: Date, calendar: Calendar, overrides: [ScheduledDay]) -> NextSession? {
        for offset in 1...7 {
            guard let next = calendar.date(byAdding: .day, value: offset, to: date) else { continue }
            if let day = routineDay(of: program, on: next, calendar: calendar, overrides: overrides) {
                return NextSession(day: day, weekday: Weekday(date: next, calendar: calendar))
            }
        }
        return nil
    }
}

extension PlannedDay {
    /// The planned session, strength or run; `nil` on a rest day or with no program.
    public var routineDay: RoutineDay? {
        switch self {
        case .strength(let day), .run(let day): day
        case .noProgram, .rest: nil
        }
    }
}
