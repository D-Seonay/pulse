import HealthKit
@testable import PulseHealth
import Testing

/// HealthKit lève une exception Objective-C, que Swift ne rattrape pas, quand une demande ou une vérification d'accès porte sur
/// le tracé d'une course (`HKSeriesType.workoutRoute()`) sans l'entraînement auquel il se rattache (`HKWorkoutType`) : l'app
/// plantait à chaque ouverture en 1.0.5 (9) et (10). Chaque ensemble de types passé à Apple Santé garde donc le parent.
struct HealthKitTypeSetsTests {
    @Test(arguments: [
        ("lecture", HealthKitTypes.read),
        ("parcours de course", HealthKitReader.runPathTypes),
        ("écriture", Set(HealthKitWorkoutWriter.shared.map { $0 as HKObjectType }))
    ])
    func workoutRouteComesWithItsWorkout(_ name: String, _ types: Set<HKObjectType>) {
        guard types.contains(HKSeriesType.workoutRoute()) else { return }
        #expect(types.contains(HKWorkoutType.workoutType()), "\(name) : le tracé sans l'entraînement")
    }

    /// L'âge de forme lit la VO2 max : elle fait partie de la demande d'accès, comme les autres types lus.
    @Test func vo2MaxIsRead() {
        #expect(HealthKitTypes.read.contains(HKQuantityType(.vo2Max)))
    }

    /// Le flux menstruel n'est demandé qu'à qui allume « Tenir compte de mon cycle » (#243), jamais avec les autres types.
    @Test func menstrualFlowIsOnlyAskedOnItsOwn() {
        #expect(!HealthKitTypes.read.contains(HKCategoryType(.menstrualFlow)))
        #expect(HealthKitReader.cycleTypes == [HKCategoryType(.menstrualFlow)])
    }
}
