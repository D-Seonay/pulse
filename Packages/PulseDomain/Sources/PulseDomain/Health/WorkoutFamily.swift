import Foundation

/// The families of Apple Health workouts other than run and bike, and the effort assumed for them without a heart rate.
/// Raw values are kept in the local cache (`CachedHealthSample.value`): they do not change.
public enum WorkoutFamily: Int, Sendable, CaseIterable {
    /// Swimming, rowing, elliptical, cross-country skiing…
    case endurance = 1
    /// HIIT, cross training, boxing, jump rope…
    case intermittent = 2
    /// Strength and conditioning recorded by another app.
    case strength = 3
    /// Team, racket and combat sports.
    case sports = 4
    /// Yoga, Pilates, stretching, cool-down…
    case mobility = 5
    /// Walking and hiking.
    case walking = 6

    /// The RPE counted when the workout has no average heart rate. Walking and hiking are 3 (« modéré »
    /// on the CR-10 scale): an hour of walking counts 180, half a strength session, instead of the 300 of
    /// endurance; a hard uphill hike usually has a heart rate, which takes precedence.
    public var defaultRPE: Double {
        switch self {
        case .endurance: 5
        case .intermittent: 7
        case .strength: 6
        case .sports: 6
        case .mobility: 2
        case .walking: 3
        }
    }

    /// The family kept in `value`; a missing or unknown value is endurance.
    public init(storedValue: Double?) {
        self = storedValue.flatMap { Self(rawValue: Int($0)) } ?? .endurance
    }
}
