import HealthKit
import PulseHealth
import Testing

struct WorkoutRecordingKindTests {
    @Test func kindsMapToHealthKitTypes() {
        #expect(WorkoutRecordingKind.outdoorRun.activityType == .running)
        #expect(WorkoutRecordingKind.outdoorRun.locationType == .outdoor)
        #expect(WorkoutRecordingKind.indoorCrossTraining.activityType == .crossTraining)
        #expect(WorkoutRecordingKind.indoorCrossTraining.locationType == .indoor)
    }
}
