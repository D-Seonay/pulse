import HealthKit
import PulseDomain

/// The Apple Health workout type of a logged activity. Each type falls in the same family (`HealthKitWorkoutFamily`) as the
/// activity, so the default effort is the same whichever app recorded it.
public enum HealthKitActivityType {
    public static func workoutType(of activity: ActivityType) -> HKWorkoutActivityType {
        activity.healthKitType
    }
}

extension ActivityType {
    var healthKitType: HKWorkoutActivityType {
        switch self {
        case .pilates: .pilates
        case .yoga: .yoga
        case .golf: .golf
        case .swimming: .swimming
        case .tennis: .tennis
        // Apple Health has no padel: the closest racket sport played in pairs on a small court.
        case .padel: .pickleball
        case .badminton: .badminton
        case .squash: .squash
        case .tableTennis: .tableTennis
        case .football: .soccer
        case .basketball: .basketball
        case .volleyball: .volleyball
        case .handball: .handball
        case .rugby: .rugby
        case .boxing: .boxing
        case .martialArts: .martialArts
        case .climbing: .climbing
        case .dance: .socialDance
        case .hiking: .hiking
        case .walking: .walking
        case .skiing: .downhillSkiing
        case .surfing: .surfingSports
        case .hiit: .highIntensityIntervalTraining
        case .other: .other
        }
    }
}
