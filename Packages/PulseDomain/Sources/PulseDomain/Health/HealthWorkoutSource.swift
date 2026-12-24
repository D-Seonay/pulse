import Foundation

/// The workouts Apple Health brings to Pulse: the runs and bike rides recorded by the watch (spec M6 §3).
public enum WorkoutSignal: String, Sendable, CaseIterable {
    case run
    case ride

    public var kind: HealthSampleKind {
        switch self {
        case .run: .run
        case .ride: .ride
        }
    }

    public var sessionKind: SessionKind {
        switch self {
        case .run: .run
        case .ride: .ride
        }
    }
}

/// Anchored read of Apple Health workouts. Implemented by `PulseHealth`; separate from `HealthSampleSource` so that sources
/// that only read nights have nothing to provide.
public protocol HealthWorkoutSource: Sendable {
    /// What changed for a workout type since `anchor`, looking only at those started after `start`. Each added workout carries its
    /// start, end, duration, distance and average heart rate when Apple Health has them.
    func workoutChanges(of signal: WorkoutSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges

    /// What changed since `anchor` for workouts other than run and bike, started after `start`. Each added workout is of type
    /// `.otherWorkout`, its family (`WorkoutFamily.rawValue`) in `value`.
    func otherWorkoutChanges(since anchor: Data?, from start: Date) async throws -> HealthSampleChanges
}

/// A source that does not read other workouts.
public struct OtherWorkoutsUnsupported: Error, Equatable {
    public init() {}
}

extension HealthWorkoutSource {
    /// By default, a source does not read other workouts: the read fails and the cache stays as it is.
    public func otherWorkoutChanges(since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        throw OtherWorkoutsUnsupported()
    }
}

/// What Apple Health knows about a run's route: its distance samples and, when there is one, its track
/// (`HKWorkoutRoute`). Read for the time of the best segment calculation, never kept.
public struct HealthRunPath: Sendable, Equatable {
    public var distances: [RunDistanceSample]
    /// Empty if the run has no track, or if its distance samples are enough: it is then not read.
    public var route: [RunTrackPoint]

    public init(distances: [RunDistanceSample] = [], route: [RunTrackPoint] = []) {
        self.distances = distances
        self.route = route
    }
}

/// Reads a run's route from Apple Health, for its best segment over 5 km, 10 km and half marathon. Implemented by
/// `PulseHealth`.
public protocol HealthRunPathSource: Sendable {
    /// The route of the workout with identifier `healthKitUUID`; `nil` if it is no longer in Apple Health.
    func runPath(healthKitUUID: String) async throws -> HealthRunPath?
}
