import Foundation

/// Summary of a night's sleep. Minutes per stage are zero when the source gives no stages; otherwise deep, light, REM and no
/// stage add up to `asleepMinutes`, and `awakeMinutes` counts the awake time of the main block.
public struct SleepSummary: Sendable, Equatable, Codable {
    public var asleepMinutes: Int
    public var deepMinutes: Int?
    public var coreMinutes: Int?
    public var remMinutes: Int?
    public var unspecifiedMinutes: Int?
    public var awakeMinutes: Int?

    public init(asleepMinutes: Int, deepMinutes: Int?, coreMinutes: Int? = nil, remMinutes: Int? = nil,
                unspecifiedMinutes: Int? = nil, awakeMinutes: Int? = nil) {
        self.asleepMinutes = asleepMinutes
        self.deepMinutes = deepMinutes
        self.coreMinutes = coreMinutes
        self.remMinutes = remMinutes
        self.unspecifiedMinutes = unspecifiedMinutes
        self.awakeMinutes = awakeMinutes
    }
}

/// Where a night's resting heart rate comes from.
public enum RestingHeartRateSource: String, Sendable, Equatable, Codable {
    /// The lowest heart rate of the main sleep block (5th percentile of the asleep measurements).
    case overnightLowest
    /// The Apple Health « FC au repos » sample closest to waking, for lack of enough measurements during sleep.
    case appleNearWake
}

/// A night's measurements, attached to the wake-up day (`day` = local midnight of the wake-up day).
public struct NightSample: Sendable, Equatable, Codable {
    public var day: Date
    public var sdnnMs: Double?
    /// The number of SDNN measurements averaged in `sdnnMs`; `nil` when unknown (fixtures).
    public var sdnnSampleCount: Int?
    public var restingHeartRate: Double?
    /// Where `restingHeartRate` comes from; `nil` when unknown (fixtures).
    public var restingHeartRateSource: RestingHeartRateSource?
    /// The Apple « FC au repos » sample closest to waking, kept even when `restingHeartRate` is the lowest heart rate of the
    /// night: a night without enough measurements is then compared to Apple values, never to night minimums.
    /// Recomputed at each aggregation, never stored.
    public var appleRestingHeartRate: Double?
    public var sleep: SleepSummary?

    public init(day: Date, sdnnMs: Double?, sdnnSampleCount: Int? = nil, restingHeartRate: Double?,
                restingHeartRateSource: RestingHeartRateSource? = nil, appleRestingHeartRate: Double? = nil,
                sleep: SleepSummary?) {
        self.day = day
        self.sdnnMs = sdnnMs
        self.sdnnSampleCount = sdnnSampleCount
        self.restingHeartRate = restingHeartRate
        self.restingHeartRateSource = restingHeartRateSource
        self.appleRestingHeartRate = appleRestingHeartRate
        self.sleep = sleep
    }
}
