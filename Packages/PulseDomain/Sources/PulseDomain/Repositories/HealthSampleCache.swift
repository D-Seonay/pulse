import Foundation

/// Local cache of Apple Health samples and read anchors (spec M2 §5.4).
public protocol HealthSampleCache: Sendable {
    func samples(kind: HealthSampleKind, from: Date, to: Date) async throws -> [CachedHealthSample]
    func insert(_ samples: [CachedHealthSample]) async throws
    /// Applies an anchored read in a single write: removes the samples of the type (all if full read, otherwise those
    /// deleted or returned in `added`), inserts `added`, prunes those of the type started more than `healthCacheRetention(for:)` before
    /// the most recent, then saves the new anchor. Other types do not move. A failure leaves nothing half done.
    func apply(_ changes: HealthSampleChanges) async throws
    func anchor(for kind: HealthSampleKind) async throws -> Data?
    func saveAnchor(_ data: Data, for kind: HealthSampleKind) async throws
    /// Clears samples and anchors.
    func clear() async throws
}

/// What the cache keeps before the most recent sample of a type. Nights: the `NightSignal.cycleHistoryDays` days that
/// the luteal baseline reads when cycle tracking enables it (the score usually reads only 60), plus two days of margin
/// (a night starts the day before). Workouts, weight and body fat: one year, plus two days, for the
/// stats and the weight curve (spec M7 §6 and §14). Raw heart rate, written several times an hour: the
/// `NightSignal.heartRateHistoryDays` days that the nighttime resting heart rate reads, plus two days.
public func healthCacheRetention(for kind: HealthSampleKind) -> TimeInterval {
    switch kind {
    case .sdnn, .restingHeartRate, .sleep: Double(NightSignal.cycleHistoryDays + 2) * 86_400
    case .heartRate: Double(NightSignal.heartRateHistoryDays + 2) * 86_400
    case .run, .ride, .otherWorkout, .bodyMass, .bodyFat: 367 * 86_400
    }
}
