import Foundation
import PulseDomain

/// A curve point with its baseline: the HRV or resting heart rate of a night (or of a week over a year).
public struct BaselinePoint: Sendable, Equatable, Identifiable {
    public var date: Date
    public var value: Double
    public var baseline: Double?

    public var id: Date { date }

    public init(date: Date, value: Double, baseline: Double?) {
        self.date = date
        self.value = value
        self.baseline = baseline
    }
}

/// A sleep bar: minutes asleep, including the share of deep sleep when known. When at least one night of the bucket has its
/// stages, the four stages (deep included) share the bar's height (spec sleep §6.5).
public struct SleepPoint: Sendable, Equatable, Identifiable {
    public var date: Date
    public var asleepMinutes: Double
    public var deepMinutes: Double?
    public var coreMinutes: Double?
    public var remMinutes: Double?
    public var unspecifiedMinutes: Double?

    public var id: Date { date }

    /// True if the bar splits into stages; otherwise only deep sleep is known (or nothing).
    public var hasStages: Bool { coreMinutes != nil }

    public init(date: Date, asleepMinutes: Double, deepMinutes: Double?, coreMinutes: Double? = nil, remMinutes: Double? = nil,
                unspecifiedMinutes: Double? = nil) {
        self.date = date
        self.asleepMinutes = asleepMinutes
        self.deepMinutes = deepMinutes
        self.coreMinutes = coreMinutes
        self.remMinutes = remMinutes
        self.unspecifiedMinutes = unspecifiedMinutes
    }
}

/// The share of each stage in the sleep of only the nights that have their stages, from 0 to 1; the four add up to 1.
public struct StageShares: Sendable, Equatable {
    public var deep: Double
    public var core: Double
    public var rem: Double
    public var unspecified: Double

    public init(deep: Double, core: Double, rem: Double, unspecified: Double) {
        self.deep = deep
        self.core = core
        self.rem = rem
        self.unspecified = unspecified
    }
}

/// The number of days in a fitness category over the period.
public struct CategoryCount: Sendable, Equatable, Identifiable {
    public var category: RecoveryCategory
    public var days: Int

    public var id: RecoveryCategory { category }

    public init(category: RecoveryCategory, days: Int) {
        self.category = category
        self.days = days
    }
}

/// The Biometrics view: HRV, resting heart rate and sleep trends, mean score and days by fitness state (spec M7 §7).
public struct BiometryStats: Sendable, Equatable {
    public var hrv: StatsComparison?
    public var restingHeartRate: StatsComparison?
    /// The mean sleep per measured night, in minutes.
    public var sleepMinutes: StatsComparison?
    /// The share of deep sleep, from 0 to 1; `nil` without a night that knows the sleep and its deep share.
    public var deepShare: Double?
    /// The share of each stage over only the nights that have their stages; `nil` without any.
    public var stageShares: StageShares?
    public var score: StatsComparison?
    public var hrvPoints: [BaselinePoint]
    public var restingPoints: [BaselinePoint]
    public var sleepPoints: [SleepPoint]
    /// Always the four categories, in the order of `RecoveryCategory.allCases`.
    public var categories: [CategoryCount]

    /// The HRV, heart rate and sleep means ignore the days estimated by check-in (no measurement); the score and the breakdown
    /// count them.
    public static func make(recoveries: [DailyRecovery], period: StatsPeriod, now: Date, calendar: Calendar) -> BiometryStats {
        let interval = period.interval(now: now, calendar: calendar)
        let previousInterval = period.previousInterval(now: now, calendar: calendar)
        let rows = dailyRows(recoveries, calendar: calendar)
        let current = rows.filter { interval.start <= $0.day && $0.day < interval.end }
        let previous = rows.filter { previousInterval.start <= $0.day && $0.day < previousInterval.end }
        let measured = current.filter { !$0.recovery.isEstimated }
        let previousMeasured = previous.filter { !$0.recovery.isEstimated }
        let bucket = period.chartBucket

        func comparison(_ value: (DailyRecovery) -> Double?, measuredOnly: Bool = true) -> StatsComparison? {
            let values = (measuredOnly ? measured : current).compactMap { value($0.recovery) }
            let previousValues = (measuredOnly ? previousMeasured : previous).compactMap { value($0.recovery) }
            return average(values).map { StatsComparison(value: $0, previous: average(previousValues)) }
        }

        return BiometryStats(
            hrv: comparison { $0.sdnnMs },
            restingHeartRate: comparison { $0.restingHeartRate },
            // An incomplete night (under 3 h recorded, #197) does not count in the mean; the bars still show it.
            sleepMinutes: comparison { $0.asleepMinutes.flatMap { SleepGoal.isIncompleteNight(asleepMinutes: $0) ? nil : Double($0) } },
            deepShare: deepShare(of: measured),
            stageShares: stageShares(of: measured.map(\.recovery)),
            score: comparison({ $0.score }, measuredOnly: false),
            hrvPoints: baselinePoints(of: measured, bucket: bucket, calendar: calendar, value: { $0.sdnnMs },
                                      baseline: { $0.sdnnBaselineMs }),
            restingPoints: baselinePoints(of: measured, bucket: bucket, calendar: calendar, value: { $0.restingHeartRate },
                                          baseline: { $0.restingHeartRateBaseline }),
            sleepPoints: sleepPoints(of: measured, bucket: bucket, calendar: calendar),
            categories: RecoveryCategory.allCases.map { category in
                CategoryCount(category: category, days: current.filter { $0.recovery.category == category }.count)
            })
    }

    // MARK: - Rows

    private struct DayRow {
        let day: Date
        let recovery: DailyRecovery
    }

    /// One row per calendar day, the most recently updated if two share the day, in chronological order.
    private static func dailyRows(_ recoveries: [DailyRecovery], calendar: Calendar) -> [DayRow] {
        var latest: [Date: DailyRecovery] = [:]
        for recovery in recoveries {
            let day = calendar.startOfDay(for: recovery.day)
            if let kept = latest[day], kept.updatedAt >= recovery.updatedAt { continue }
            latest[day] = recovery
        }
        return latest.map { DayRow(day: $0.key, recovery: $0.value) }.sorted { $0.day < $1.day }
    }

    // MARK: - Curves

    /// The start of the day, or of the Monday of the week, that contains `date`.
    private static func bucketStart(of date: Date, bucket: StatsBucket, calendar: Calendar) -> Date {
        bucket == .day ? calendar.startOfDay(for: date) : WeekSchedule.weekStart(of: date, calendar: calendar)
    }

    /// The rows grouped by bucket, chronological: one group per night over short periods, per week over a year.
    private static func grouped(_ rows: [DayRow], bucket: StatsBucket, calendar: Calendar) -> [(start: Date, rows: [DailyRecovery])] {
        Dictionary(grouping: rows) { bucketStart(of: $0.day, bucket: bucket, calendar: calendar) }
            .map { (start: $0.key, rows: $0.value.map(\.recovery)) }
            .sorted { $0.start < $1.start }
    }

    /// One point per bucket that has at least one value; the baseline is averaged over the nights that have one.
    private static func baselinePoints(of rows: [DayRow], bucket: StatsBucket, calendar: Calendar, value: (DailyRecovery) -> Double?,
                                       baseline: (DailyRecovery) -> Double?) -> [BaselinePoint] {
        grouped(rows, bucket: bucket, calendar: calendar).compactMap { group in
            average(group.rows.compactMap(value)).map {
                BaselinePoint(date: group.start, value: $0, baseline: average(group.rows.compactMap(baseline)))
            }
        }
    }

    /// A bar's height is the mean of `asleepMinutes` of all the nights in the bucket. If at least one night has its stages, their
    /// share (over those nights only) splits that height: the slices always add up to the bar. Otherwise only the mean deep sleep is
    /// given, as before the stages.
    private static func sleepPoints(of rows: [DayRow], bucket: StatsBucket, calendar: Calendar) -> [SleepPoint] {
        grouped(rows, bucket: bucket, calendar: calendar).compactMap { group in
            guard let height = average(group.rows.compactMap { $0.asleepMinutes.map(Double.init) }) else { return nil }
            guard let shares = stageShares(of: group.rows) else {
                let deep = average(group.rows.compactMap { $0.deepMinutes.map(Double.init) })
                return SleepPoint(date: group.start, asleepMinutes: height, deepMinutes: deep)
            }
            return SleepPoint(date: group.start, asleepMinutes: height, deepMinutes: shares.deep * height,
                              coreMinutes: shares.core * height, remMinutes: shares.rem * height,
                              unspecifiedMinutes: shares.unspecified * height)
        }
    }

    /// The stage shares over the nights that have their stages (and a non-zero sleep), weighted by their duration.
    private static func stageShares(of recoveries: [DailyRecovery]) -> StageShares? {
        let staged = recoveries.filter { ($0.asleepMinutes ?? 0) > 0 && $0.coreMinutes != nil }
        func total(_ minutes: KeyPath<DailyRecovery, Int?>) -> Double {
            Double(staged.reduce(0) { $0 + ($1[keyPath: minutes] ?? 0) })
        }
        let asleep = total(\.asleepMinutes)
        guard asleep > 0 else { return nil }
        return StageShares(deep: total(\.deepMinutes) / asleep, core: total(\.coreMinutes) / asleep,
                           rem: total(\.remMinutes) / asleep, unspecified: total(\.unspecifiedMinutes) / asleep)
    }

    // MARK: - Means

    /// The deep share over only the nights that know the sleep and its deep share.
    private static func deepShare(of rows: [DayRow]) -> Double? {
        let nights = rows.compactMap { row -> (asleep: Int, deep: Int)? in
            guard let asleep = row.recovery.asleepMinutes, let deep = row.recovery.deepMinutes else { return nil }
            return (asleep, deep)
        }
        let asleep = nights.reduce(0) { $0 + $1.asleep }
        guard asleep > 0 else { return nil }
        return Double(nights.reduce(0) { $0 + $1.deep }) / Double(asleep)
    }

    private static func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}
