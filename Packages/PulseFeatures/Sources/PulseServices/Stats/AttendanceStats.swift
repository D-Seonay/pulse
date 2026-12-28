import Foundation
import PulseDomain

/// A cell of the attendance matrix: a day and its intensity level, from 0 (no session or bike ride) to 4.
public struct AttendanceDay: Sendable, Equatable, Identifiable {
    public var date: Date
    public var level: Int
    public var isFuture: Bool
    /// Another Apple Health workout that day (swimming, HIIT, sport…, `HealthActivities`): shown with a neutral mark when no session
    /// already makes it a trained day. It counts neither in the level nor in the streak.
    public var hasActivity: Bool

    public var id: Date { date }

    public init(date: Date, level: Int, isFuture: Bool, hasActivity: Bool = false) {
        self.date = date
        self.level = level
        self.isFuture = isFuture
        self.hasActivity = hasActivity
    }
}

/// The Attendance view: matrix of the last 16 weeks, streak, best streak and tiles for the period (spec M7 §9).
public struct AttendanceStats: Sendable, Equatable {
    public static let matrixWeeks = 16

    /// 16 columns of 7 days (Monday → Sunday), the current week last.
    public var weeks: [[AttendanceDay]]
    public var streak: StreakSummary
    public var best: BestStreak?
    public var sessionsInPeriod: Int
    public var sessionsTotal: Int
    public var firstSession: Date?
    /// The mean duration of the sessions in the period; `nil` without a session that has a duration.
    public var averageMinutes: Double?
    /// The most frequent start hour over the period (0…23); `nil` without sessions.
    public var usualHour: Int?
    /// The successful weeks over those of the period, from 0 to 1; `nil` without a judgeable week.
    public var regularity: Double?

    // swiftlint:disable function_parameter_count
    /// `activities`: the start times of the other Apple Health workouts, shown in the matrix only.
    public static func make(sessions: [WorkoutSession], activities: [Date] = [], target: Int, historyStart: Date?, period: StatsPeriod,
                            now: Date, calendar: Calendar, breaks: [TrainingBreak] = []) -> AttendanceStats {
        // The tiles count the same sessions as the streak. The matrix also shows finished bike rides: biking does not count for the
        // streak (spec M6 §5), but a ride is still an active day.
        let counted = sessions.filter(WeekStreak.counts)
        let interval = period.interval(now: now, calendar: calendar)
        let inPeriod = counted.filter { interval.start <= $0.startedAt && $0.startedAt < interval.end }
        let minutes = inPeriod.compactMap { TrainingLoad.loadSession($0)?.minutes }

        return AttendanceStats(
            weeks: matrix(sessions.filter(showsInMatrix), activities: activities, now: now, calendar: calendar),
            streak: WeekStreak.summary(sessions: sessions, target: target, historyStart: historyStart, now: now, calendar: calendar,
                                       breaks: breaks),
            best: WeekStreak.best(sessions: sessions, target: target, historyStart: historyStart, now: now, calendar: calendar,
                                  breaks: breaks),
            sessionsInPeriod: inPeriod.count,
            sessionsTotal: counted.count,
            firstSession: counted.map(\.startedAt).min(),
            averageMinutes: minutes.isEmpty ? nil : minutes.reduce(0, +) / Double(minutes.count),
            usualHour: usualHour(of: inPeriod, calendar: calendar),
            regularity: regularity(sessions: sessions, target: target, historyStart: historyStart, interval: interval, now: now,
                                   calendar: calendar, breaks: breaks))
    }
    // swiftlint:enable function_parameter_count

    /// A matrix cell: a session that counts for the streak, a finished bike ride (read from Apple Health) or a logged activity.
    /// Abandoned sessions stay out of the matrix.
    public static func showsInMatrix(_ session: WorkoutSession) -> Bool {
        WeekStreak.counts(session) || (session.status == .completed && (session.kind == .ride || session.kind == .activity))
    }

    /// The most frequent start hour, the earliest on a tie.
    private static func usualHour(of sessions: [WorkoutSession], calendar: Calendar) -> Int? {
        var perHour = [Int: Int]()
        for session in sessions {
            perHour[calendar.component(.hour, from: session.startedAt), default: 0] += 1
        }
        return perHour.min { ($1.value, $0.key) < ($0.value, $1.key) }?.key
    }

    // swiftlint:disable function_parameter_count
    /// The weeks (Monday) that overlap the period, without going back before the week of `historyStart`; the current week is only
    /// judged if it is already successful. A week touched by a training break is judged only if it succeeded.
    private static func regularity(sessions: [WorkoutSession], target: Int, historyStart: Date?, interval: DateInterval,
                                   now: Date, calendar: Calendar, breaks: [TrainingBreak]) -> Double? {
        guard let historyStart else { return nil }
        let perWeek = WeekStreak.weeklyCounts(sessions: sessions, calendar: calendar)
        let current = WeekSchedule.weekStart(of: now, calendar: calendar)
        let firstWeek = WeekSchedule.weekStart(of: historyStart, calendar: calendar)
        var week = max(WeekSchedule.weekStart(of: interval.start, calendar: calendar), firstWeek)
        var total = 0
        var successful = 0
        while week <= current {
            let success = (perWeek[week] ?? 0) >= target
            let paused = breaks.touchWeek(startingOn: week, calendar: calendar)
            if (week < current && !paused) || success {
                total += 1
                if success { successful += 1 }
            }
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: week), next > week else { break }
            week = next
        }
        return total > 0 ? Double(successful) / Double(total) : nil
    }
    // swiftlint:enable function_parameter_count

    /// The 16 weeks ending with the current week, from the oldest to the most recent, over the `shown` sessions and the other
    /// workouts `activities`.
    private static func matrix(_ shown: [WorkoutSession], activities: [Date], now: Date, calendar: Calendar) -> [[AttendanceDay]] {
        let today = calendar.startOfDay(for: now)
        let current = WeekSchedule.weekStart(of: now, calendar: calendar)
        let mondays = (0..<matrixWeeks).reversed().compactMap { calendar.date(byAdding: .weekOfYear, value: -$0, to: current) }
        let days = mondays.map { monday in
            (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
        }

        var loads = [Date: Double]()
        var trained = Set<Date>()
        for session in shown {
            let day = calendar.startOfDay(for: session.startedAt)
            trained.insert(day)
            loads[day, default: 0] += TrainingLoad.loadSession(session)?.load ?? 0
        }
        let window = Set(days.joined())
        let thresholds = quartiles(of: window.compactMap { loads[$0] }.filter { $0 > 0 })
        let active = Set(activities.map { calendar.startOfDay(for: $0) })

        return days.map { week in
            week.map { day in
                AttendanceDay(date: day, level: level(trained: trained.contains(day), load: loads[day] ?? 0, thresholds: thresholds),
                              isFuture: day > today, hasActivity: active.contains(day))
            }
        }
    }

    /// The thresholds q1, q2, q3 at the nearest rank (25%, 50%, 75%); empty without a load.
    static func quartiles(of loads: [Double]) -> [Double] {
        let sorted = loads.sorted()
        guard !sorted.isEmpty else { return [] }
        return [0.25, 0.5, 0.75].map { sorted[max(0, Int((Double(sorted.count) * $0).rounded(.up)) - 1)] }
    }

    /// 0 without a session; 1 for a trained day without a computable load; otherwise 1 to 4 by the thresholds.
    static func level(trained: Bool, load: Double, thresholds: [Double]) -> Int {
        guard trained else { return 0 }
        guard load > 0, thresholds.count == 3 else { return 1 }
        return 1 + thresholds.filter { load > $0 }.count
    }
}
