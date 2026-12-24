import Foundation

public enum HealthSampleKind: String, Sendable, Codable, CaseIterable {
    case sdnn
    case restingHeartRate
    /// The raw heart rate, read for the lowest heart rate of the night (engine spec #118).
    case heartRate
    case sleep
    case run
    case ride
    case bodyMass
    case bodyFat
    /// Apple Health workouts other than run and bike (swimming, HIIT, sports, strength from another app…). Kept
    /// in the cache only, never in a session: their family (`WorkoutFamily`) is in `value`.
    case otherWorkout
}

/// An Apple Health sample cached locally, rebuildable (spec M2 §5.4). Never synced, never exported.
public struct CachedHealthSample: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var kind: HealthSampleKind
    public var start: Date
    public var end: Date
    public var value: Double?
    public var sleepStage: SleepStage?
    public var distanceMeters: Double?
    public var averageHeartRate: Double?
    public var durationMinutes: Double?
    public var healthKitUUID: String?
    public var sourceBundleID: String?
    public var fetchedAt: Date

    public init(id: UUID = UUID(), kind: HealthSampleKind, start: Date, end: Date, value: Double? = nil, sleepStage: SleepStage? = nil,
                distanceMeters: Double? = nil, averageHeartRate: Double? = nil, durationMinutes: Double? = nil,
                healthKitUUID: String? = nil, sourceBundleID: String? = nil, fetchedAt: Date) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
        self.value = value
        self.sleepStage = sleepStage
        self.distanceMeters = distanceMeters
        self.averageHeartRate = averageHeartRate
        self.durationMinutes = durationMinutes
        self.healthKitUUID = healthKitUUID
        self.sourceBundleID = sourceBundleID
        self.fetchedAt = fetchedAt
    }
}
