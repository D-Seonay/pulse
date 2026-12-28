import Foundation

/// A sport or activity done outside Pulse's strength and run sessions (Pilates, golf, swimming...), logged by hand as a
/// session of kind `SessionKind.activity`. The raw values are stored and synced: never rename them.
public enum ActivityType: String, Sendable, Codable, CaseIterable {
    case pilates
    case yoga
    case golf
    case swimming
    case tennis
    case padel
    case badminton
    case squash
    case tableTennis
    case football
    case basketball
    case volleyball
    case handball
    case rugby
    case boxing
    case martialArts
    case climbing
    case dance
    case hiking
    case walking
    case skiing
    case surfing
    case hiit
    case other

    /// The family it shares with the Apple Health workouts of the same type (`HealthKitWorkoutFamily`): its default effort.
    public var family: WorkoutFamily {
        switch self {
        case .pilates, .yoga: .mobility
        case .golf, .tennis, .padel, .badminton, .squash, .tableTennis, .football, .basketball, .volleyball, .handball, .rugby,
             .dance:
            .sports
        case .boxing, .martialArts, .hiit: .intermittent
        case .climbing: .strength
        case .hiking, .walking: .walking
        case .swimming, .skiing, .surfing, .other: .endurance
        }
    }

    /// The effort proposed before the user picks one, on the CR-10 scale: the family's.
    public var defaultRPE: Double {
        family.defaultRPE
    }

    /// The metabolic equivalent of a typical session, from the Compendium of Physical Activities (2024): what the energy
    /// written to Apple Health is computed from.
    public var met: Double {
        switch self {
        case .pilates: 3.0
        case .yoga: 2.5
        case .golf: 4.8
        case .swimming: 7.0
        case .tennis: 7.3
        case .padel: 6.0
        case .badminton: 5.5
        case .squash: 7.3
        case .tableTennis: 4.0
        case .football: 7.0
        case .basketball: 6.5
        case .volleyball: 4.0
        case .handball: 8.0
        case .rugby: 8.3
        case .boxing: 7.8
        case .martialArts: 5.3
        case .climbing: 5.8
        case .dance: 5.0
        case .hiking: 6.0
        case .walking: 3.5
        case .skiing: 5.3
        case .surfing: 3.0
        case .hiit: 8.0
        case .other: 4.0
        }
    }

    /// The stored raw value read back; an unknown value (written by a newer version) is `other`.
    public init(storedValue: String) {
        self = Self(rawValue: storedValue) ?? .other
    }
}
