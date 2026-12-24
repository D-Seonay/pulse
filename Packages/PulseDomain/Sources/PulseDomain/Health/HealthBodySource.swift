import Foundation

/// The body measurements Apple Health brings to Pulse: weight and body fat (spec M7 §14).
public enum BodySignal: String, Sendable, CaseIterable {
    case bodyMass
    case bodyFat

    public var kind: HealthSampleKind {
        switch self {
        case .bodyMass: .bodyMass
        case .bodyFat: .bodyFat
        }
    }
}

/// Anchored read of weight and body fat from Apple Health. Implemented by `PulseHealth`; separate from `HealthSampleSource`
/// so that sources that only read nights have nothing to provide.
public protocol HealthBodySource: Sendable {
    /// Like `workoutChanges`: without a usable anchor, a full read (`isFullRead`) of the samples after `start`.
    /// `value` in kg for weight, as a 0…100 percentage for body fat.
    func bodyChanges(of signal: BodySignal, since anchor: Data?, from start: Date) async throws -> HealthSampleChanges
}
