import Foundation
import PulseDomain
import PulseRecoveryEngine

/// A load bar: minutes × RPE of the period (day or week starting at `start`), per discipline.
public struct LoadBar: Sendable, Equatable, Identifiable {
    public var start: Date
    public var strength: Double
    public var run: Double
    public var ride: Double
    /// The activities logged by hand (Pilates, golf...).
    public var activity: Double

    public var id: Date { start }

    public init(start: Date, strength: Double, run: Double, ride: Double, activity: Double = 0) {
        self.start = start
        self.strength = strength
        self.run = run
        self.ride = ride
        self.activity = activity
    }
}

public struct LoadTotals: Sendable, Equatable {
    public var tonnageKg: Double
    public var runMeters: Double
    public var rideMeters: Double
    public var minutes: Double
    public var sessions: Int
    /// The share of strength training in the load, from 0 to 1; `nil` without a load.
    public var strengthShare: Double?
    /// The load (minutes × RPE) of the period alone, per discipline: the bars, on the other hand, cover whole weeks.
    public var strengthLoad: Double
    public var runLoad: Double
    public var rideLoad: Double
    public var activityLoad: Double

    public var totalLoad: Double { strengthLoad + runLoad + rideLoad + activityLoad }

    public init(tonnageKg: Double, runMeters: Double, rideMeters: Double, minutes: Double, sessions: Int, strengthShare: Double?,
                strengthLoad: Double = 0, runLoad: Double = 0, rideLoad: Double = 0, activityLoad: Double = 0) {
        self.tonnageKg = tonnageKg
        self.runMeters = runMeters
        self.rideMeters = rideMeters
        self.minutes = minutes
        self.sessions = sessions
        self.strengthShare = strengthShare
        self.strengthLoad = strengthLoad
        self.runLoad = runLoad
        self.rideLoad = rideLoad
        self.activityLoad = activityLoad
    }
}

/// The recap sentence under the curve, chosen by rule (spec M7 §6).
public enum LoadVerdict: Sendable, Equatable {
    case deload(until: Date)
    case optimal(weeks: Int)
    case elevated(days: Int)
    case low
    case steady
}

/// The Load view: the day's ratio, curve, bars per discipline, totals and recap (spec M7 §6).
public struct LoadStats: Sendable, Equatable {
    public var today: ACWRResult?
    /// The acute load (7 days) on the same weekday of the week before, for the tile comparison; `nil` without a ratio that day.
    public var acuteWeekBefore: Double?
    public var ratioPoints: [StatsPoint]
    /// The days missing before the first ratio; `nil` from 28 days of history.
    public var daysUntilRatio: Int?
    public var verdict: LoadVerdict?
    public var bars: [LoadBar]
    public var totals: LoadTotals

    // swiftlint:disable function_parameter_count
    /// `extra`: the load of the other Apple Health workouts (`HealthActivities`). It counts in the ratio, its curve and its recap,
    /// as on Today; the bars and totals stay those of the sessions, per discipline.
    public static func make(sessions: [WorkoutSession], extra: [LoadSession] = [], onboardingCompletedAt: Date?, deloadUntil: Date?,
                            period: StatsPeriod, now: Date, calendar: Calendar) -> LoadStats {
        // Same sessions and same history start as Today: `sessions` is the whole history.
        let start = TrainingLoad.historyStart(sessions: sessions, onboardingCompletedAt: onboardingCompletedAt)
        let historyStart = start ?? now
        let counted = sessions
            .filter { $0.status == .completed || $0.status == .abandoned }
            .map { CountedSession(session: $0, load: TrainingLoad.loadSession($0)) }
        let ratios = DailyRatios(loads: counted.compactMap(\.load) + extra, historyStart: historyStart, calendar: calendar)

        let today = TrainingLoad.acwr(sessions: sessions, extra: extra, historyStart: start, now: now, calendar: calendar)
        let weekBefore = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let interval = period.interval(now: now, calendar: calendar)
        let inPeriod = counted.filter { interval.start <= $0.session.startedAt && $0.session.startedAt < interval.end }
        let barStart = bucketStart(of: interval.start, bucket: period.loadBucket, calendar: calendar)
        let inBars = counted.filter { barStart <= $0.session.startedAt && $0.session.startedAt < interval.end }

        return LoadStats(
            today: today,
            acuteWeekBefore: ratios.result(on: weekBefore)?.acute,
            ratioPoints: ratioPoints(ratios: ratios, interval: interval, bucket: period.chartBucket, calendar: calendar),
            daysUntilRatio: daysUntilRatio(historyStart: historyStart, now: now, calendar: calendar),
            verdict: verdict(ratios: ratios, deloadUntil: deloadUntil, now: now, calendar: calendar),
            bars: bars(of: inBars, interval: interval, bucket: period.loadBucket, calendar: calendar),
            totals: totals(of: inPeriod))
    }
    // swiftlint:enable function_parameter_count

    // MARK: - Curve

    /// One point per day (one per Sunday over a year), only for the days where the ratio exists.
    private static func ratioPoints(ratios: DailyRatios, interval: DateInterval, bucket: StatsBucket, calendar: Calendar) -> [StatsPoint] {
        days(in: interval, calendar: calendar).compactMap { day in
            if bucket == .week, calendar.component(.weekday, from: day) != 1 { return nil }
            return ratios.result(on: day).map { StatsPoint(date: day, value: $0.ratio) }
        }
    }

    private static func daysUntilRatio(historyStart: Date, now: Date, calendar: Calendar) -> Int? {
        let first = calendar.startOfDay(for: historyStart)
        let elapsed = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: now)).day ?? 0
        let missing = LoadCalculator.requiredHistoryDays - 1 - elapsed
        return missing > 0 ? missing : nil
    }

    // MARK: - Recap

    /// The ongoing deload wins; otherwise the recap follows the day's ratio, with the length of the current streak.
    private static func verdict(ratios: DailyRatios, deloadUntil: Date?, now: Date, calendar: Calendar) -> LoadVerdict? {
        if let deloadUntil, deloadUntil >= calendar.startOfDay(for: now) { return .deload(until: deloadUntil) }
        guard let ratio = ratios.result(on: now)?.ratio else { return nil }
        switch ACWRZone(ratio: ratio) {
        case .undertraining:
            return .low
        case .elevated, .risk:
            return .elevated(days: streak(of: ratios, endingOn: now, calendar: calendar) { $0 != .optimal && $0 != .undertraining })
        case .optimal:
            break
        }
        let weeks = streak(of: ratios, endingOn: now, calendar: calendar) { $0 == .optimal } / 7
        return weeks >= 1 ? .optimal(weeks: weeks) : .steady
    }

    /// The number of consecutive days, up to today, whose ratio satisfies `matches`; the streak stops at the first day without a
    /// ratio.
    private static func streak(of ratios: DailyRatios, endingOn now: Date, calendar: Calendar, matches: (ACWRZone) -> Bool) -> Int {
        var count = 0
        var day = calendar.startOfDay(for: now)
        while let ratio = ratios.result(on: day)?.ratio, matches(ACWRZone(ratio: ratio)) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    // MARK: - Bars and totals

    /// The start of the day, or of the Monday of the week, that contains `date`.
    private static func bucketStart(of date: Date, bucket: StatsBucket, calendar: Calendar) -> Date {
        bucket == .day ? calendar.startOfDay(for: date) : WeekSchedule.weekStart(of: date, calendar: calendar)
    }

    /// One bar per bucket over the whole period, empty buckets included. Each bar covers its whole bucket, Monday to Sunday for a
    /// week: the first one, when the period starts mid-week, therefore also counts the sessions from before the period, to avoid
    /// showing a dip that does not exist. The totals, on the other hand, stay on the period alone.
    private static func bars(of sessions: [CountedSession], interval: DateInterval, bucket: StatsBucket, calendar: Calendar) -> [LoadBar] {
        func start(of date: Date) -> Date { bucketStart(of: date, bucket: bucket, calendar: calendar) }
        var bars: [Date: LoadBar] = [:]
        var cursor = start(of: interval.start)
        let step = bucket == .day ? 1 : 7
        while cursor < interval.end {
            bars[cursor] = LoadBar(start: cursor, strength: 0, run: 0, ride: 0)
            guard let next = calendar.date(byAdding: .day, value: step, to: cursor) else { break }
            cursor = next
        }
        for counted in sessions {
            guard let load = counted.load?.load else { continue }
            let key = start(of: counted.session.startedAt)
            switch counted.session.kind {
            case .strength: bars[key]?.strength += load
            case .run: bars[key]?.run += load
            case .ride: bars[key]?.ride += load
            case .activity: bars[key]?.activity += load
            }
        }
        return bars.values.sorted { $0.start < $1.start }
    }

    /// The number of sessions, the tonnage and the distances come from all counted sessions, even without a duration; the minutes,
    /// and the strength share of the load, only from the sessions whose duration is known.
    private static func totals(of sessions: [CountedSession]) -> LoadTotals {
        let loads = sessions.compactMap { counted in counted.load.map { (kind: counted.session.kind, load: $0) } }
        let totalLoad = loads.reduce(0) { $0 + $1.load.load }
        func load(_ kind: SessionKind) -> Double { loads.filter { $0.kind == kind }.reduce(0) { $0 + $1.load.load } }
        let strengthLoad = load(.strength)
        func distance(_ kind: SessionKind) -> Double {
            sessions.filter { $0.session.kind == kind }.reduce(0) { $0 + ($1.session.distanceMeters ?? 0) }
        }
        return LoadTotals(
            tonnageKg: sessions.filter { $0.session.kind == .strength }.reduce(0) { $0 + $1.session.tonnageKg },
            runMeters: distance(.run),
            rideMeters: distance(.ride),
            minutes: loads.reduce(0) { $0 + $1.load.minutes },
            sessions: sessions.count,
            strengthShare: totalLoad > 0 ? strengthLoad / totalLoad : nil,
            strengthLoad: strengthLoad, runLoad: load(.run), rideLoad: load(.ride), activityLoad: load(.activity))
    }

    private static func days(in interval: DateInterval, calendar: Calendar) -> [Date] {
        var days: [Date] = []
        var day = interval.start
        while day < interval.end {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }
}

/// A counted session (finished or abandoned) and its load, `nil` when its duration is unknown.
private struct CountedSession {
    let session: WorkoutSession
    let load: LoadSession?
}

/// The acute / chronic ratio of a given day, computed by `LoadCalculator` over only the sessions of its 28 days: one computation
/// per day of the period does not reread the whole history.
private struct DailyRatios {
    let loads: [LoadSession]
    let historyStart: Date
    let calendar: Calendar

    func result(on day: Date) -> ACWRResult? {
        let dayStart = calendar.startOfDay(for: day)
        guard let windowStart = calendar.date(byAdding: .day, value: -(LoadCalculator.requiredHistoryDays - 1), to: dayStart),
              let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
        let window = loads.filter { windowStart <= $0.date && $0.date < dayEnd }
        return LoadCalculator(calendar: calendar).acwr(sessions: window, asOf: dayStart, historyStart: historyStart)
    }
}
