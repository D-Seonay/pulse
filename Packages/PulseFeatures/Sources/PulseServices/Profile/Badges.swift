import Foundation
import PulseDomain

public enum BadgeKind: Sendable, Equatable, Hashable {
    /// Successful weeks in a row.
    case streak(weeks: Int)
    /// A number of counted sessions.
    case sessions(count: Int)
    /// A calendar month with `Badges.fullMonthWeeks` successful weeks.
    case firstFullMonth
}

/// A consistency badge: earned (with its date) or to earn (with its progress).
public struct Badge: Sendable, Equatable, Identifiable {
    public var kind: BadgeKind
    /// `nil` until the badge is earned.
    public var earnedAt: Date?
    /// The progress: weeks in a row, sessions, or successful weeks of the best month.
    public var current: Int
    public var goal: Int

    public init(kind: BadgeKind, earnedAt: Date?, current: Int, goal: Int) {
        self.kind = kind
        self.earnedAt = earnedAt
        self.current = current
        self.goal = goal
    }

    public var progress: Double { goal > 0 ? min(1, Double(current) / Double(goal)) : 1 }

    public var id: BadgeKind { kind }
}

/// The showcase: earned badges, oldest to most recent, and at most one next badge per family.
public struct BadgeShelf: Sendable, Equatable {
    public var earned: [Badge]
    /// In the order streak, sessions, first month; a fully earned family no longer appears in it.
    public var next: [Badge]

    public init(earned: [Badge], next: [Badge]) {
        self.earned = earned
        self.next = next
    }
}

/// The consistency badges, computed from the sessions and never stored (spec M7 §13). Weeks are judged with today's goal,
/// like the streak (spec M7 §9).
public enum Badges {
    public static let streakGoals = [4, 8, 12, 26, 52]
    public static let sessionGoals = [10, 50, 100, 250, 500]
    public static let fullMonthWeeks = 4

    public static func make(sessions: [WorkoutSession], target: Int, historyStart: Date?, now: Date,
                            calendar: Calendar, breaks: [TrainingBreak] = []) -> BadgeShelf {
        let counted = sessions.filter(WeekStreak.counts).sorted { $0.startedAt < $1.startedAt }
        let weeks = successfulWeeks(counted: counted, target: target, historyStart: historyStart, now: now, calendar: calendar,
                                    breaks: breaks)
        let streak = WeekStreak.summary(sessions: sessions, target: target, historyStart: historyStart, now: now,
                                        calendar: calendar, breaks: breaks).streak

        let streakDates = streakEarnings(weeks)
        let sessionDates = Dictionary(uniqueKeysWithValues: sessionGoals.compactMap { goal in
            counted.count >= goal ? (goal, counted[goal - 1].startedAt) : nil
        })
        let month = monthProgress(weeks, calendar: calendar)

        var earned: [Badge] = []
        for goal in streakGoals {
            if let date = streakDates[goal] {
                earned.append(Badge(kind: .streak(weeks: goal), earnedAt: date, current: goal, goal: goal))
            }
        }
        for goal in sessionGoals {
            if let date = sessionDates[goal] {
                earned.append(Badge(kind: .sessions(count: goal), earnedAt: date, current: goal, goal: goal))
            }
        }
        if let date = month.earnedAt {
            earned.append(Badge(kind: .firstFullMonth, earnedAt: date, current: fullMonthWeeks, goal: fullMonthWeeks))
        }

        var next: [Badge] = []
        if let goal = streakGoals.first(where: { streakDates[$0] == nil }) {
            next.append(Badge(kind: .streak(weeks: goal), earnedAt: nil, current: streak, goal: goal))
        }
        if let goal = sessionGoals.first(where: { sessionDates[$0] == nil }) {
            next.append(Badge(kind: .sessions(count: goal), earnedAt: nil, current: counted.count, goal: goal))
        }
        if month.earnedAt == nil {
            next.append(Badge(kind: .firstFullMonth, earnedAt: nil, current: month.best, goal: fullMonthWeeks))
        }

        // Chronological; on the same date, the build order (streak, sessions, month).
        let chronological = earned.enumerated()
            .sorted { ($0.element.earnedAt ?? .distantPast, $0.offset) < ($1.element.earnedAt ?? .distantPast, $1.offset) }
            .map(\.element)
        return BadgeShelf(earned: chronological, next: next)
    }

    /// A successful week: its Monday and the start of the session that made it reach the goal.
    private struct SuccessfulWeek {
        var monday: Date
        var reachedAt: Date
    }

    // swiftlint:disable function_parameter_count
    /// The weeks from the week of `historyStart` to the current week, `nil` in place of a missed week (the current week is
    /// successful only once its goal is reached). Empty with no history start. A week touched by a training break
    /// that missed its target is left out: it neither counts nor breaks a run.
    private static func successfulWeeks(counted: [WorkoutSession], target: Int, historyStart: Date?, now: Date,
                                        calendar: Calendar, breaks: [TrainingBreak]) -> [SuccessfulWeek?] {
        guard let historyStart else { return [] }
        var perWeek = [Date: [Date]]()
        for session in counted {
            perWeek[WeekSchedule.weekStart(of: session.startedAt, calendar: calendar), default: []].append(session.startedAt)
        }
        let current = WeekSchedule.weekStart(of: now, calendar: calendar)
        var week = WeekSchedule.weekStart(of: historyStart, calendar: calendar)
        var weeks: [SuccessfulWeek?] = []
        while week <= current {
            let starts = perWeek[week] ?? []
            if starts.count >= target {
                weeks.append(SuccessfulWeek(monday: week, reachedAt: starts[target - 1]))
            } else if !breaks.touchWeek(startingOn: week, calendar: calendar) {
                weeks.append(nil)
            }
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: week), next > week else { break }
            week = next
        }
        return weeks
    }
    // swiftlint:enable function_parameter_count

    /// For each streak tier reached, the date of the session that made the week succeed in which the run reached it.
    private static func streakEarnings(_ weeks: [SuccessfulWeek?]) -> [Int: Date] {
        var dates: [Int: Date] = [:]
        var run = 0
        for week in weeks {
            guard let week else {
                run = 0
                continue
            }
            run += 1
            for goal in streakGoals where run >= goal && dates[goal] == nil { dates[goal] = week.reachedAt }
        }
        return dates
    }

    /// The first calendar month (the one of the week's Monday) with `fullMonthWeeks` successful weeks, dated by the 4th; otherwise
    /// the best number of successful weeks in a month.
    private static func monthProgress(_ weeks: [SuccessfulWeek?], calendar: Calendar) -> (earnedAt: Date?, best: Int) {
        var perMonth: [DateComponents: [SuccessfulWeek]] = [:]
        var order: [DateComponents] = []
        for week in weeks.compactMap({ $0 }) {
            let month = calendar.dateComponents([.year, .month], from: week.monday)
            if perMonth[month] == nil { order.append(month) }
            perMonth[month, default: []].append(week)
        }
        let earnedAt = order.lazy.compactMap { month -> Date? in
            guard let weeks = perMonth[month], weeks.count >= fullMonthWeeks else { return nil }
            return weeks[fullMonthWeeks - 1].reachedAt
        }.first
        return (earnedAt, perMonth.values.map(\.count).max() ?? 0)
    }
}
