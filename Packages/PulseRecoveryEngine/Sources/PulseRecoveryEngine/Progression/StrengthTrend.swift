import Foundation
import PulseDomain

/// The projected trend of an exercise's estimated 1RM (issue #150, after Overload §7.10): a linear-log model
/// `1RM(t) = a + b × ln(t)`, fitted by least squares on the best estimated 1RM (Brzycki) of each week, `t` in weeks
/// since the start of training, plus 1. The projected gain is capped at 4% of the current 1RM per month. Pure calculation.
public enum StrengthTrend {
    /// At least 6 weeks with data…
    public static let minimumWeeks = 6
    /// … spread over at least 8 weeks.
    public static let minimumSpanWeeks = 8
    /// The projected curve stops at 12 weeks.
    public static let horizonWeeks = 12
    /// The projected gain is capped at 4% of the current 1RM per month (about +50% per year, the high end of a first year).
    public static let maximumMonthlyGain = 0.04
    /// Beyond a year, the long-term goal has no date.
    public static let goalHorizonWeeks = 52
    static let weekSeconds: TimeInterval = 7 * 86_400
    static let monthSeconds: TimeInterval = 30.44 * 86_400

    /// The best estimated 1RM of a week, dated at the start of the week.
    public struct Point: Sendable, Equatable {
        public var weekStart: Date
        public var oneRepMaxKg: Double

        public init(weekStart: Date, oneRepMaxKg: Double) {
            self.weekStart = weekStart
            self.oneRepMaxKg = oneRepMaxKg
        }
    }

    /// The set that reaches a long-term goal: its session, itself and its date.
    public struct GoalHit: Sendable, Equatable {
        public var sessionID: UUID
        public var setID: UUID
        public var date: Date
    }

    /// The fitted model: `intercept + slope × ln(t)`, `t` in weeks since `origin`, plus 1.
    public struct Fit: Sendable, Equatable {
        /// `a`: the model's estimated 1RM at `t = 1`.
        public var intercept: Double
        /// `b`: the gain per unit of `ln(t)`.
        public var slope: Double
        public var origin: Date

        /// False when `slope ≤ 0`: the detail screen says « Stable sur la période » and draws nothing.
        public var isRising: Bool { slope > 0 }

        /// The model without a cap at `date`.
        public func value(at date: Date) -> Double {
            intercept + slope * log(StrengthTrend.modelWeeks(date, origin: origin))
        }

        /// The projected estimated 1RM at `date`, gain capped at 4% of the current 1RM per month.
        public func projected(at date: Date, now: Date) -> Double {
            let current = value(at: now)
            let months = max(0, date.timeIntervalSince(now) / StrengthTrend.monthSeconds)
            return min(value(at: date), current * (1 + StrengthTrend.maximumMonthlyGain * months))
        }

        /// The dotted curve, one value per week from `now` to +12 weeks; empty without a positive trend.
        public func projection(now: Date) -> [Point] {
            guard isRising else { return [] }
            return (0...StrengthTrend.horizonWeeks).map { weeks in
                let date = now.addingTimeInterval(Double(weeks) * StrengthTrend.weekSeconds)
                return Point(weekStart: date, oneRepMaxKg: projected(at: date, now: now))
            }
        }

        /// The current rate, in kilos of estimated 1RM per month: the model's slope today (`slope / t`), capped; 0 without
        /// a positive trend.
        public func monthlyRateKg(now: Date) -> Double {
            guard isRising else { return 0 }
            let perWeek = slope / StrengthTrend.modelWeeks(now, origin: origin)
            let perMonth = perWeek * StrengthTrend.monthSeconds / StrengthTrend.weekSeconds
            return min(perMonth, value(at: now) * StrengthTrend.maximumMonthlyGain)
        }

        /// The day the capped model reaches `targetOneRepMaxKg`: today if it is already within reach, `nil` beyond a year or
        /// without a positive trend.
        public func goalDate(targetOneRepMaxKg target: Double, now: Date) -> Date? {
            guard isRising else { return nil }
            let current = value(at: now)
            guard current > 0 else { return nil }
            if target <= current { return now }
            let solvedWeeks = exp((target - intercept) / slope) - 1
            let solved = origin.addingTimeInterval(solvedWeeks * StrengthTrend.weekSeconds)
            let capped = now.addingTimeInterval((target / current - 1) / StrengthTrend.maximumMonthlyGain * StrengthTrend.monthSeconds)
            let date = max(solved, capped)
            guard date.timeIntervalSince(now) <= Double(StrengthTrend.goalHorizonWeeks) * StrengthTrend.weekSeconds else { return nil }
            return date
        }
    }

    /// The best estimated 1RM of each week, Monday to Sunday whatever the first weekday of `calendar` (Sunday in the
    /// United States), like the streak and Planning, from oldest to most recent, over the working sets (normal or to
    /// failure) of at most 12 reps of finished or abandoned sessions. Warmups and drop sets are not included.
    public static func weeklyPoints(sessions: [WorkoutSession], exercise: ExerciseReference, calendar: Calendar) -> [Point] {
        var best: [Date: Double] = [:]
        var calendar = calendar
        calendar.firstWeekday = 2
        for session in sessions where session.status == .completed || session.status == .abandoned {
            for set in session.sets where set.exercise == exercise && (set.setType == .working || set.setType == .failure) {
                guard let reps = set.actualReps, let estimate = OneRepMax.brzycki(weightKg: set.actualWeightKg ?? 0, reps: reps),
                      let week = calendar.dateInterval(of: .weekOfYear, for: session.startedAt)?.start else { continue }
                best[week] = max(best[week] ?? 0, estimate)
            }
        }
        return best.map { Point(weekStart: $0.key, oneRepMaxKg: $0.value) }.sorted { $0.weekStart < $1.weekStart }
    }

    /// The first finished or abandoned session with the exercise, warmup included.
    public static func firstSession(sessions: [WorkoutSession], exercise: ExerciseReference) -> Date? {
        sessions.filter { ($0.status == .completed || $0.status == .abandoned) && $0.sets.contains { $0.exercise == exercise } }
            .map(\.startedAt).min()
    }

    /// The start of training: the date the training age was entered minus its flat duration, at the latest the first
    /// session of the exercise; without training age, the first session.
    public static func origin(trainingAge: TrainingAge?, declaredAt: Date?, firstSession: Date, calendar: Calendar) -> Date {
        guard let trainingAge, let declaredAt,
              let start = calendar.date(byAdding: .month, value: -trainingAge.months, to: declaredAt) else { return firstSession }
        return min(start, firstSession)
    }

    /// The model fitted by least squares on `ln(t)`, or `nil` without 6 weeks of data spread over 8 weeks.
    public static func fit(_ points: [Point], origin: Date) -> Fit? {
        guard points.count >= minimumWeeks, let first = points.first?.weekStart, let last = points.last?.weekStart,
              Int((last.timeIntervalSince(first) / weekSeconds).rounded()) + 1 >= minimumSpanWeeks else { return nil }
        let xs = points.map { log(modelWeeks($0.weekStart, origin: origin)) }
        let ys = points.map(\.oneRepMaxKg)
        let count = Double(points.count)
        let meanX = xs.reduce(0, +) / count
        let meanY = ys.reduce(0, +) / count
        let sxy = zip(xs, ys).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) }
        let sxx = xs.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        guard sxx > 0 else { return nil }
        let slope = sxy / sxx
        return Fit(intercept: meanY - slope * meanX, slope: slope, origin: origin)
    }

    /// The first working set (normal or to failure, like the trend), done after the goal was set, at its load or more and its
    /// reps or more. Warmups and drop sets do not count.
    public static func goalReachingSet(_ goal: LongTermGoal, sessions: [WorkoutSession], exercise: ExerciseReference) -> GoalHit? {
        let done = sessions.filter { $0.status == .completed || $0.status == .abandoned }.sorted { $0.startedAt < $1.startedAt }
        for session in done {
            let sets = session.sets.filter { $0.exercise == exercise }.sorted { $0.order < $1.order }
            for set in sets where (set.completedAt ?? session.startedAt) >= goal.setAt
                && goal.isReached(setType: set.setType, weightKg: set.actualWeightKg, reps: set.actualReps) {
                return GoalHit(sessionID: session.id, setID: set.id, date: set.completedAt ?? session.startedAt)
            }
        }
        return nil
    }

    /// The model's `t`: weeks since the origin, plus 1, never below 1.
    static func modelWeeks(_ date: Date, origin: Date) -> Double {
        max(1, date.timeIntervalSince(origin) / weekSeconds + 1)
    }
}
