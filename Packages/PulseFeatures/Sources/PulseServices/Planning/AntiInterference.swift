import Foundation
import PulseDomain
import PulseRecoveryEngine

/// What the anti-interference rules read for the current week (spec M6 §9).
public struct AntiInterferenceInput: Sendable {
    public var program: Program
    public var profile: UserProfile
    /// The lines of the current dated week, for all reasons.
    public var lines: [ScheduledDay]
    /// The sessions from 8 days before today to the end of the week.
    public var sessions: [WorkoutSession]
    public var nights: [NightSample]
    public var directory: ExerciseDirectory
    public var calendar: Calendar
    public var now: Date

    public init(program: Program, profile: UserProfile, lines: [ScheduledDay], sessions: [WorkoutSession], nights: [NightSample],
                directory: ExerciseDirectory, calendar: Calendar, now: Date) {
        self.program = program
        self.profile = profile
        self.lines = lines
        self.sessions = sessions
        self.nights = nights
        self.directory = directory
        self.calendar = calendar
        self.now = now
    }
}

/// A line a rule wants on a day of the dated week.
public struct RuleLine: Sendable, Equatable {
    public var date: Date
    public var routine: RoutineDay?
    public var movedFromDate: Date?
    public var reason: MoveReason
    public var text: String

    public init(date: Date, routine: RoutineDay?, movedFromDate: Date? = nil, reason: MoveReason, text: String) {
        self.date = date
        self.routine = routine
        self.movedFromDate = movedFromDate
        self.reason = reason
        self.text = text
    }
}

/// What the rules decide: the days they manage and the lines they want there.
public struct AntiInterferencePlan: Sendable, Equatable {
    /// Today and after, with no completed session or `.user` line: the only days where a rule line is written or erased.
    public var managedDates: [Date]
    public var lines: [RuleLine]

    public init(managedDates: [Date], lines: [RuleLine]) {
        self.managedDates = managedDates
        self.lines = lines
    }
}

/// The three anti-interference rules (spec M6 §9). They start from the template week and the `.user` lines, and ignore their
/// own lines on the days they manage: the result depends only on the week, the sessions and the nights.
public enum AntiInterference {
    /// The sleep subscore below which moderate fatigue begins.
    public static let sleepThreshold = 65.0
    public static let minimumNights = 4
    public static let daysWithoutRest = 7

    public static func plan(_ input: AntiInterferenceInput) -> AntiInterferencePlan {
        var draft = Draft(input)
        let disabled = Set(input.profile.antiInterferenceRulesDisabled)
        if !disabled.contains(.fullRestDay), needsRestDay(input, today: draft.today) {
            draft.placeRestDay()
        }
        if !disabled.contains(.noIntenseRunAfterHeavyLegs) {
            draft.spaceIntenseRuns()
        }
        return AntiInterferencePlan(managedDates: draft.managedDates, lines: draft.lines)
    }

    /// True for a line written by a rule.
    public static func isRule(_ line: ScheduledDay) -> Bool {
        line.moveReason.map { $0 != .user } ?? false
    }

    /// An easy run written by the heavy legs rule, without a move: the planned run is replaced there by an easy outing.
    public static func isEasedRun(_ line: ScheduledDay) -> Bool {
        line.moveReason == .antiInterferenceAfterHeavyLegs && line.kind == .run && line.movedFromDate == nil
    }

    /// The « au moins 6 h entre les deux » reminder: today, a planned session not done yet and a session of the other discipline
    /// already done.
    public static func needsSpacing(_ day: PlanningDay) -> Bool {
        guard day.isToday, let routine = day.routine, day.state != .done else { return false }
        let other: SessionKind = routine.kind == .strength ? .run : .strength
        return day.sessions.contains { $0.kind == other }
    }

    /// The 7 days before all had a session, and the sleep of the last 7 nights, scored against the profile's goal, averages below
    /// moderate fatigue.
    static func needsRestDay(_ input: AntiInterferenceInput, today: Date) -> Bool {
        let calendar = input.calendar
        let completed = input.sessions.filter(WeekSchedule.shows)
        let busy = (1...daysWithoutRest).allSatisfy { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return false }
            return completed.contains { calendar.isDate($0.startedAt, inSameDayAs: day) }
        }
        guard busy, let since = calendar.date(byAdding: .day, value: -(daysWithoutRest - 1), to: today) else { return false }
        let goal = SleepGoal.minutes(of: input.profile)
        let scores = input.nights.filter { $0.day >= since && $0.day <= today }.compactMap { night -> Double? in
            // An incomplete night (under 3 h recorded) does not count, as in the score.
            guard let sleep = night.sleep, !SleepGoal.isIncompleteNight(asleepMinutes: sleep.asleepMinutes) else { return nil }
            return SleepScorer.score(asleepMinutes: sleep.asleepMinutes, deepMinutes: sleep.deepMinutes, targetMinutes: goal)
        }
        guard scores.count >= minimumNights else { return false }
        return scores.reduce(0, +) / Double(scores.count) < sleepThreshold
    }
}

/// The week being computed: each day's session, the days the rules do not touch, and the lines written.
private struct Draft {
    let input: AntiInterferenceInput
    let today: Date
    let dates: [Date]
    let completed: [WorkoutSession]
    /// Past, validated, or fixed by the user; the two days of a rule move are fixed together.
    let locked: [Bool]
    var routines: [RoutineDay?]
    /// Already decided by a rule: another rule does not come back to it.
    var ruled: [Bool]
    var lines: [RuleLine] = []

    init(_ input: AntiInterferenceInput) {
        self.input = input
        let calendar = input.calendar
        today = calendar.startOfDay(for: input.now)
        let weekStart = WeekSchedule.weekStart(of: today, calendar: calendar)
        let dates = (0..<Weekday.allCases.count).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        self.dates = dates
        let completed = input.sessions.filter(WeekSchedule.shows)
        self.completed = completed
        let program = input.program
        let lines = input.lines.filter { $0.programID == nil || $0.programID == program.id }
        let locked = Self.locked(dates: dates, lines: lines, input: input, completed: completed, today: today)
        self.locked = locked
        // The rule lines of fixed days stay: they say what was planned that day.
        let base = lines.filter { line in
            !AntiInterference.isRule(line) || dates.indices.contains { locked[$0] && calendar.isDate(dates[$0], inSameDayAs: line.date) }
        }
        routines = dates.map { TodayPlanner.routineDay(of: program, on: $0, calendar: calendar, overrides: base) }
        ruled = Array(repeating: false, count: dates.count)
    }

    /// A past day, validated as it is planned now (spec M6 §4), or carrying a `.user` line. A rule move with one fixed day keeps
    /// both days: otherwise the other day would be recomputed, and the run lost or doubled.
    private static func locked(dates: [Date], lines: [ScheduledDay], input: AntiInterferenceInput, completed: [WorkoutSession],
                               today: Date) -> [Bool] {
        let calendar = input.calendar
        let current = ScheduleContext(program: input.program, overrides: lines, sessions: completed,
                                      restWeekdays: input.profile.restWeekdays, calendar: calendar)
        var locked = dates.map { date in
            date < today || WeekSchedule.day(on: date, context: current, today: today).state == .done
                || lines.contains { !AntiInterference.isRule($0) && calendar.isDate($0.date, inSameDayAs: date) }
        }
        for line in lines where AntiInterference.isRule(line) {
            guard let origin = line.movedFromDate,
                  let target = dates.firstIndex(where: { calendar.isDate($0, inSameDayAs: line.date) }),
                  let source = dates.firstIndex(where: { calendar.isDate($0, inSameDayAs: origin) }),
                  locked[target] || locked[source] else { continue }
            locked[target] = true
            locked[source] = true
        }
        return locked
    }

    var managedDates: [Date] {
        dates.indices.filter { !locked[$0] }.map { dates[$0] }
    }

    private func isFree(_ index: Int) -> Bool {
        !locked[index] && !ruled[index]
    }

    /// Rule 3: the next planned day of the week, today included, becomes a rest day. If that day is fixed (a refusal, a session
    /// already done), the rule looks no further: the rest does not slide from day to day.
    mutating func placeRestDay() {
        guard let index = dates.indices.first(where: { dates[$0] >= today && routines[$0] != nil }), isFree(index) else { return }
        routines[index] = nil
        ruled[index] = true
        lines.append(RuleLine(date: dates[index], routine: nil, reason: .antiInterferenceRestDay,
                              text: String(localized: "Repos placé : 7 jours sans repos et sommeil court", bundle: .module)))
    }

    /// Rule 1: an interval or long run on the same day or the day after a heavy legs session changes day, or becomes an easy run.
    mutating func spaceIntenseRuns() {
        for index in dates.indices where isFree(index) {
            guard let run = routines[index], run.kind == .run, run.runType == .intervals || run.runType == .long,
                  followsHeavyLegs(dates[index]) else { continue }
            if let target = dates.indices.first(where: { isFreeForRun($0, other: index) }) {
                routines[target] = run
                routines[index] = nil
                ruled[target] = true
                ruled[index] = true
                lines.append(RuleLine(date: dates[index], routine: nil, reason: .antiInterferenceAfterHeavyLegs,
                                      text: String(localized: "Course déplacée : 36 h après les jambes", bundle: .module)))
                lines.append(RuleLine(date: dates[target], routine: run, movedFromDate: dates[index],
                                      reason: .antiInterferenceAfterHeavyLegs,
                                      text: String(localized: "Déplacée : 36 h après les jambes", bundle: .module)))
            } else {
                ruled[index] = true
                lines.append(RuleLine(date: dates[index], routine: run, reason: .antiInterferenceAfterHeavyLegs,
                                      text: String(localized: "Sortie facile : 36 h après les jambes", bundle: .module)))
            }
        }
    }

    /// A rest day that is not a mandatory rest, with no heavy legs session the day before or the same day.
    private func isFreeForRun(_ index: Int, other: Int) -> Bool {
        let weekday = Weekday(date: dates[index], calendar: input.calendar)
        return index != other && isFree(index) && routines[index] == nil && !input.profile.restWeekdays.contains(weekday)
            && !followsHeavyLegs(dates[index])
    }

    /// A heavy legs session, done or planned, on the same day or the day before `date`.
    private func followsHeavyLegs(_ date: Date) -> Bool {
        let calendar = input.calendar
        guard let previous = calendar.date(byAdding: .day, value: -1, to: date) else { return false }
        return [previous, date].contains { isHeavyLegsDay($0) }
    }

    private func isHeavyLegsDay(_ date: Date) -> Bool {
        let calendar = input.calendar
        let done = completed.filter { calendar.isDate($0.startedAt, inSameDayAs: date) }
        if done.contains(where: { HeavyLegs.isHeavy($0, directory: input.directory) }) { return true }
        // A past day counts only for what was done; an upcoming day also for what is planned.
        guard date >= today, done.isEmpty, let index = dates.firstIndex(where: { calendar.isDate($0, inSameDayAs: date) }),
              let routine = routines[index] else { return false }
        return HeavyLegs.isHeavy(routine, directory: input.directory)
    }
}
