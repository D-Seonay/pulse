import HealthKit
import PulseDomain
@testable import PulseHealth
import Testing

/// A logged activity is written with an Apple Health type of its own family: read back by another app, or recorded by the
/// watch instead, it weighs the same in the load.
@Test(arguments: ActivityType.allCases)
func activityIsWrittenWithATypeOfItsFamily(_ activity: ActivityType) {
    let type = HealthKitActivityType.workoutType(of: activity)
    #expect(HealthKitWorkoutFamily.family(of: type) == activity.family)
    #expect(!HealthKitWorkoutFamily.sessionTypes.contains(type))
}

/// Two activities never share a type, except none: each keeps its identity in Apple Health.
@Test func activitiesHaveDistinctTypes() {
    let types = ActivityType.allCases.map { HealthKitActivityType.workoutType(of: $0).rawValue }
    #expect(Set(types).count == types.count)
}
