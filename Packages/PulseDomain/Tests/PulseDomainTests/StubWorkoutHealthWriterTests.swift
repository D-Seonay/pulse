import Foundation
@testable import PulseDomain
import Testing

struct StubWorkoutHealthWriterTests {
    @Test func stubFindsAWorkoutBySessionID() async {
        let stub = StubWorkoutHealthWriter()
        let session = UUID()
        let workout = UUID()
        #expect(await stub.workoutID(forSession: session) == nil)
        await stub.setWorkout(workout, forSession: session)
        #expect(await stub.workoutID(forSession: session) == workout)
        #expect(await stub.workoutID(forSession: UUID()) == nil)
    }

    @Test func stubReturnsTheConfiguredHeartRate() async {
        let stub = StubWorkoutHealthWriter()
        let workout = UUID()
        #expect(await stub.heartRateSummary(workoutID: workout) == nil)
        let summary = WorkoutHeartRateSummary(average: 128, max: 171)
        await stub.setHeartRate(summary, forWorkout: workout)
        #expect(await stub.heartRateSummary(workoutID: workout) == summary)
    }
}
