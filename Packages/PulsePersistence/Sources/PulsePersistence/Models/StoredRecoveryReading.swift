import Foundation
import PulseDomain
import SwiftData

/// The ten raw values read from Apple Health for a day, kept in the local store: never synced with iCloud.
/// One reading per day: `day` is a unique key (the local store is not subject to the CloudKit rules).
/// The four stage minutes (light, REM, no stage, awake) arrived in V7, the civil day key in V9.
@Model
public final class StoredRecoveryReading {
    @Attribute(.unique) public var day: Date = Date()
    public var sdnnMs: Double?
    public var sdnnBaselineMs: Double?
    public var restingHeartRate: Double?
    public var restingHeartRateBaseline: Double?
    public var asleepMinutes: Int?
    public var deepMinutes: Int?
    public var coreMinutes: Int?
    public var remMinutes: Int?
    public var unspecifiedMinutes: Int?
    public var awakeMinutes: Int?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    /// The civil day, « 2026-11-27 », added in V9; `nil` for a reading written before, its key is then derived from `day`.
    public var dayKey: String?

    public init(day: Date, dayKey: String? = nil, from recovery: DailyRecovery, at date: Date) {
        self.day = day
        self.dayKey = dayKey
        createdAt = date
        apply(recovery, at: date)
    }

    public func apply(_ recovery: DailyRecovery, at date: Date) {
        sdnnMs = recovery.sdnnMs
        sdnnBaselineMs = recovery.sdnnBaselineMs
        restingHeartRate = recovery.restingHeartRate
        restingHeartRateBaseline = recovery.restingHeartRateBaseline
        asleepMinutes = recovery.asleepMinutes
        deepMinutes = recovery.deepMinutes
        coreMinutes = recovery.coreMinutes
        remMinutes = recovery.remMinutes
        unspecifiedMinutes = recovery.unspecifiedMinutes
        awakeMinutes = recovery.awakeMinutes
        updatedAt = date
    }

    /// True if the ten values are nil: the row is then useless.
    public var isEmpty: Bool {
        sdnnMs == nil && sdnnBaselineMs == nil && restingHeartRate == nil && restingHeartRateBaseline == nil
            && asleepMinutes == nil && deepMinutes == nil && coreMinutes == nil && remMinutes == nil
            && unspecifiedMinutes == nil && awakeMinutes == nil
    }

    /// Copies the ten values into `recovery`.
    public func fill(_ recovery: inout DailyRecovery) {
        recovery.sdnnMs = sdnnMs
        recovery.sdnnBaselineMs = sdnnBaselineMs
        recovery.restingHeartRate = restingHeartRate
        recovery.restingHeartRateBaseline = restingHeartRateBaseline
        recovery.asleepMinutes = asleepMinutes
        recovery.deepMinutes = deepMinutes
        recovery.coreMinutes = coreMinutes
        recovery.remMinutes = remMinutes
        recovery.unspecifiedMinutes = unspecifiedMinutes
        recovery.awakeMinutes = awakeMinutes
    }
}
