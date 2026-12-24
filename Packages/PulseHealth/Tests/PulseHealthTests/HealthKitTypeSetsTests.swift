import HealthKit
@testable import PulseHealth
import Testing

/// HealthKit raises an Objective-C exception, which Swift does not catch, when an access request or check covers
/// the route of a run (`HKSeriesType.workoutRoute()`) without the workout it belongs to (`HKWorkoutType`): the app
/// crashed on every launch in 1.0.5 (9) and (10). So every set of types passed to Apple Health keeps the parent.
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

    /// The fitness age reads VO2 max: it is part of the access request, like the other types read.
    @Test func vo2MaxIsRead() {
        #expect(HealthKitTypes.read.contains(HKQuantityType(.vo2Max)))
    }

    /// Menstrual flow is only requested from whoever turns on « Tenir compte de mon cycle » (#243), never with the other types.
    @Test func menstrualFlowIsOnlyAskedOnItsOwn() {
        #expect(!HealthKitTypes.read.contains(HKCategoryType(.menstrualFlow)))
        #expect(HealthKitReader.cycleTypes == [HKCategoryType(.menstrualFlow)])
    }
}
