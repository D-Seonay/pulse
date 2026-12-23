import Foundation
import PulseDomain

/// A workout written in Apple Health by two apps (#198): a Garmin outing that Garmin Connect and Strava each write there
/// has two Apple Health identifiers, and the import by identifier made two sessions of it (load, week count and
/// anti-interference rules doubled). Only one of the two is kept.
///
/// Two workouts are the same when they come from different sources, of the same type (run, ride, or same family for the
/// others), and their common time covers at least half of the shorter one: the rule of `RunDuplicates`. The choice is careful:
/// - two real sessions, even close together, do not overlap: a warm-up then the outing stay two sessions;
/// - one source does not write the same session twice: its workouts never merge with each other;
/// - an unknown source merges with nothing;
/// - a workout whose session carries user input (`isProtected`) is never removed.
enum HealthWorkoutDuplicates {
    /// Share of the shorter workout's duration that the common time must cover.
    static let minimumOverlap = RunDuplicates.minimumOverlap

    /// The workouts to keep, in the order received. Among duplicates, the one that carries distance and heart rate
    /// stays, then the longest, then the earliest started: the choice does not depend on read order. A workout
    /// is only removed against a kept workout: a chain A-B-C where A and C do not overlap keeps A and C.
    static func resolve(_ samples: [CachedHealthSample],
                        isProtected: (CachedHealthSample) -> Bool = { _ in false }) -> [CachedHealthSample] {
        guard samples.count > 1 else { return samples }
        let protected = Set(samples.filter(isProtected).map(\.id))
        var kept: [CachedHealthSample] = []
        for sample in samples.sorted(by: { isPreferred($0, over: $1, protected: protected) }) {
            if protected.contains(sample.id) || !kept.contains(where: { isSameWorkout(sample, $0) }) {
                kept.append(sample)
            }
        }
        let keptIDs = Set(kept.map(\.id))
        return samples.filter { keptIDs.contains($0.id) }
    }

    static func isSameWorkout(_ lhs: CachedHealthSample, _ rhs: CachedHealthSample) -> Bool {
        guard lhs.kind == rhs.kind, lhs.kind != .otherWorkout || lhs.value == rhs.value,
              let left = lhs.sourceBundleID, let right = rhs.sourceBundleID, left != right else { return false }
        let shortest = min(lhs.end.timeIntervalSince(lhs.start), rhs.end.timeIntervalSince(rhs.start))
        guard shortest > 0 else { return false }
        let common = min(lhs.end, rhs.end).timeIntervalSince(max(lhs.start, rhs.start))
        return common > 0 && common >= shortest * minimumOverlap
    }

    private static func isPreferred(_ lhs: CachedHealthSample, over rhs: CachedHealthSample, protected: Set<UUID>) -> Bool {
        let lhsProtected = protected.contains(lhs.id), rhsProtected = protected.contains(rhs.id)
        if lhsProtected != rhsProtected { return lhsProtected }
        if richness(lhs) != richness(rhs) { return richness(lhs) > richness(rhs) }
        let lhsDuration = lhs.end.timeIntervalSince(lhs.start), rhsDuration = rhs.end.timeIntervalSince(rhs.start)
        if lhsDuration != rhsDuration { return lhsDuration > rhsDuration }
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        return (lhs.healthKitUUID ?? lhs.id.uuidString) < (rhs.healthKitUUID ?? rhs.id.uuidString)
    }

    /// What the workout carries: the distance and the average heart rate, one point each.
    private static func richness(_ sample: CachedHealthSample) -> Int {
        ((sample.distanceMeters ?? 0) > 0 ? 1 : 0) + (sample.averageHeartRate != nil ? 1 : 0)
    }
}
