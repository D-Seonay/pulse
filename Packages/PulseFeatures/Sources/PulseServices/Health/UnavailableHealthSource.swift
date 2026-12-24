import Foundation
import PulseDomain

/// Production fallback when Apple Health is unavailable on the device: every call fails, the history falls back on the cache.
public struct UnavailableHealthSource: HealthSampleSource, HealthWorkoutSource, HealthBodySource, HealthFitnessSource,
    HealthCycleSource {
    public enum Failure: Error, Equatable {
        case unavailable
    }

    public init() {}

    public func requestAuthorization() async throws {
        throw Failure.unavailable
    }

    public func profileHints() async throws -> HealthProfileHints {
        throw Failure.unavailable
    }

    public func changes(of signal: NightSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        throw Failure.unavailable
    }

    public func workoutChanges(of signal: WorkoutSignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        throw Failure.unavailable
    }

    public func bodyChanges(of signal: BodySignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges {
        throw Failure.unavailable
    }

    /// Nothing to ask for: Apple Health does not exist on this device.
    public func needsVO2MaxAuthorization() async -> Bool {
        false
    }

    public func vo2MaxSamples(from: Date, to: Date) async throws -> [TimedSample] {
        throw Failure.unavailable
    }

    public func requestMenstrualFlowAuthorization() async throws {
        throw Failure.unavailable
    }

    public func menstrualFlowDays(from: Date, to: Date) async throws -> [Date] {
        throw Failure.unavailable
    }
}
