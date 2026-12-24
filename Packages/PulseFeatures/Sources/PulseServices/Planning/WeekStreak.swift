import Foundation
import PulseDomain

/// A week of the streak pillar: its counted sessions against the goal.
public struct StreakWeek: Sendable, Equatable, Identifiable {
    /// The Monday of the week, at midnight.
    public var weekStart: Date
    public var count: Int
    public var target: Int
    public var isCurrent: Bool
    /// A training break covers at least one of its days and the week did not reach its target: it neither counts nor breaks
    /// the streak.
    public var isPaused: Bool

    public init(weekStart: Date, count: Int, target: Int, isCurrent: Bool, isPaused: Bool = false) {
        self.weekStart = weekStart
        self.count = count
        self.target = target
        self.isCurrent = isCurrent
        self.isPaused = isPaused && count < target
    }

    public var id: Date { weekStart }

    public var isSuccess: Bool { count >= target }

    /// The share of the goal reached, between 0 and 1.
    public var progress: Double {
        target > 0 ? min(1, Double(count) / Double(target)) : 1
    }
}

/// The streak: successful weeks in a row and the pillar of the last weeks (spec M6 §5).
public struct StreakSummary: Sendable, Equatable {
    /// The consecutive successful weeks up to last week, plus the current week if it is already successful.
    public var streak: Int
    /// The last `pillarWeeks` weeks, from the oldest to the current week.
    public var weeks: [StreakWeek]

    public init(streak: Int, weeks: [StreakWeek]) {
        self.streak = streak
        self.weeks = weeks
    }

    public var currentWeek: StreakWeek? { weeks.last }
}

/// The longest run of successful weeks in the history.
public struct BestStreak: Sendable, Equatable {
    public var weeks: Int
    /// The Monday of the run's first week.
    public var firstWeek: Date
    /// The Monday of its last week.
    public var lastWeek: Date

    public init(weeks: Int, firstWeek: Date, lastWeek: Date) {
        self.weeks = weeks
        self.firstWeek = firstWeek
        self.lastWeek = lastWeek
    }
}

public enum WeekStreak {
    /// The height of the pillar.
    public static let pillarWeeks = 12

    /// The week's goal: the sessions of the program's template week, otherwise the profile's training days; at least 1.
    public static func target(program: Program?, profile: UserProfile?) -> Int {
        max(1, program?.sessionsPerWeek ?? profile?.trainingDaysPerWeek ?? 1)
    }

    /// A finished strength session, from any source, or a run: bike and walking do not count.
    public static func counts(_ session: WorkoutSession) -> Bool {
        session.status == .completed && (session.kind == .strength || session.kind == .run)
    }

    /// `historyStart`: the end of the onboarding or the first session, the older of the two; the streak does not go back before
    /// its week. `breaks`: the user's training breaks; a week they touch that misses its target is skipped, neither
    /// counted nor breaking the streak.
    public static func summary(sessions: [WorkoutSession], target: Int, historyStart: Date?, now: Date,
                               calendar: Calendar, breaks: [TrainingBreak] = []) -> StreakSummary {
        let current = WeekSchedule.weekStart(of: now, calendar: calendar)
        let perWeek = weeklyCounts(sessions: sessions, calendar: calendar)
        func week(_ offset: Int) -> StreakWeek? {
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: current) else { return nil }
            return StreakWeek(weekStart: start, count: perWeek[start] ?? 0, target: target, isCurrent: offset == 0,
                              isPaused: breaks.touchWeek(startingOn: start, calendar: calendar))
        }
        let weeks = (0..<pillarWeeks).reversed().compactMap(week)
        guard let historyStart else { return StreakSummary(streak: 0, weeks: weeks) }
        let firstWeek = WeekSchedule.weekStart(of: historyStart, calendar: calendar)
        var streak = (week(0)?.isSuccess ?? false) ? 1 : 0
        var offset = 1
        while let past = week(offset), past.weekStart >= firstWeek, past.isSuccess || past.isPaused {
            if past.isSuccess { streak += 1 }
            offset += 1
        }
        return StreakSummary(streak: streak, weeks: weeks)
    }

    /// The counted sessions of each week, by Monday.
    static func weeklyCounts(sessions: [WorkoutSession], calendar: Calendar) -> [Date: Int] {
        var perWeek = [Date: Int]()
        for session in sessions where counts(session) {
            perWeek[WeekSchedule.weekStart(of: session.startedAt, calendar: calendar), default: 0] += 1
        }
        return perWeek
    }

    /// The longest run of successful weeks since the week of `historyStart`; the current week counts if it is already
    /// successful. On a tie, the most recent run wins; `nil` with no history start or no successful week.
    /// A week touched by a training break that misses its target is skipped: the run goes on across it.
    public static func best(sessions: [WorkoutSession], target: Int, historyStart: Date?, now: Date,
                            calendar: Calendar, breaks: [TrainingBreak] = []) -> BestStreak? {
        guard let historyStart else { return nil }
        let current = WeekSchedule.weekStart(of: now, calendar: calendar)
        let perWeek = weeklyCounts(sessions: sessions, calendar: calendar)
        var week = WeekSchedule.weekStart(of: historyStart, calendar: calendar)
        var best: BestStreak?
        var run: BestStreak?
        while week <= current {
            if (perWeek[week] ?? 0) >= target {
                run = BestStreak(weeks: (run?.weeks ?? 0) + 1, firstWeek: run?.firstWeek ?? week, lastWeek: week)
                if let candidate = run, candidate.weeks >= (best?.weeks ?? 0) { best = candidate }
            } else if !breaks.touchWeek(startingOn: week, calendar: calendar) {
                run = nil
            }
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: week), next > week else { break }
            week = next
        }
        return best
    }
}
