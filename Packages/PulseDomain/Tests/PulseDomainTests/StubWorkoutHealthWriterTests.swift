import Foundation
@testable import PulseDomain
import Testing

struct StubWorkoutHealthWriterTests {
    @Test func stubFindsAWorkoutBySessionID() async throws {
        let stub = StubWorkoutHealthWriter()
        let session = UUID()
        let workout = UUID()
        #expect(try await stub.workoutID(forSession: session) == nil)
        await stub.setWorkout(workout, forSession: session)
        #expect(try await stub.workoutID(forSession: session) == workout)
        #expect(try await stub.workoutID(forSession: UUID()) == nil)
    }

    @Test func stubLookupAndDeleteCanFail() async throws {
        let stub = StubWorkoutHealthWriter()
        let session = UUID()
        let workout = try await stub.save(StrengthWorkoutEntry(sessionID: session, start: .now, end: .now, energyKcal: nil))
        await stub.setWorkout(workout, forSession: session)
        await stub.setFailsOnLookup(true)
        await stub.setFailsOnDelete(true)
        await #expect(throws: StubWorkoutHealthWriter.Failure.self) { try await stub.workoutID(forSession: session) }
        await #expect(throws: StubWorkoutHealthWriter.Failure.self) { try await stub.deleteWorkout(id: workout) }
        #expect(await stub.saved[workout] != nil)
        #expect(await stub.deleted.isEmpty)
        await stub.setFailsOnLookup(false)
        await stub.setFailsOnDelete(false)
        #expect(try await stub.workoutID(forSession: session) == workout)
        try await stub.deleteWorkout(id: workout)
        #expect(await stub.deleted == [workout])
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
