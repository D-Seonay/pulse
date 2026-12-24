import HealthKit
import PulseDomain

/// The family of an Apple Health workout type. Run and ride are read separately, as sessions (`WorkoutSignal`); an
/// unknown or « autre » type counts as endurance.
public enum HealthKitWorkoutFamily {
    /// The types read separately, as sessions: they are not read again as other workouts.
    public static let sessionTypes: [HKWorkoutActivityType] = [.running, .cycling]

    public static func family(of type: HKWorkoutActivityType) -> WorkoutFamily {
        switch type {
        case .highIntensityIntervalTraining, .crossTraining, .mixedCardio, .jumpRope, .kickboxing, .boxing, .martialArts,
             .cardioDance, .stairClimbing, .stairs, .stepTraining:
            .intermittent
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining, .climbing:
            .strength
        case .yoga, .pilates, .flexibility, .mindAndBody, .taiChi, .cooldown, .preparationAndRecovery, .barre:
            .mobility
        case .walking, .hiking:
            .walking
        default:
            sportsTypes.contains(type) ? .sports : .endurance
        }
    }

    /// Team, racket, combat and precision sports.
    private static let sportsTypes: Set<HKWorkoutActivityType> = [
        .americanFootball, .australianFootball, .badminton, .baseball, .basketball, .cricket, .discSports, .fencing, .handball,
        .hockey, .lacrosse, .pickleball, .racquetball, .rugby, .soccer, .softball, .squash, .tableTennis, .tennis, .volleyball,
        .waterPolo, .wrestling, .gymnastics, .trackAndField, .socialDance, .golf, .bowling, .curling, .archery, .equestrianSports,
        .play
    ]
}
