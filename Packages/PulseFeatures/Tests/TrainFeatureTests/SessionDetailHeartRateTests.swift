import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

@MainActor
@Suite struct SessionDetailHeartRateTests {
    private func linkedSession(_ fixture: TrainFixture, workoutID: UUID?) async throws -> WorkoutSession {
        var session = try await fixture.log(on: TrainClock.date(day: 1, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 8)])
        session.healthKitUUID = workoutID?.uuidString
        try await fixture.environment.workouts.save(session)
        return session
    }

    @Test func detailReadsTheHeartRateOfTheLinkedWorkout() async throws {
        let writer = StubWorkoutHealthWriter()
        let workoutID = UUID()
        await writer.setHeartRate(WorkoutHeartRateSummary(average: 118, max: 162), forWorkout: workoutID)
        let fixture = TrainFixture(healthWriter: writer)
        let session = try await linkedSession(fixture, workoutID: workoutID)
        let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
        await model.load()
        #expect(model.heartRateText == "FC moyenne 118 · max 162")
        #expect(model.heartRateSpokenText == "Fréquence cardiaque moyenne 118 battements par minute, maximale 162")
        // Le groupe d'en-tête cache ses enfants à VoiceOver : la FC doit être dans son libellé.
        #expect(model.headerSpokenText.hasSuffix("Fréquence cardiaque moyenne 118 battements par minute, maximale 162"))
    }

    @Test func detailShowsNothingWithoutWorkoutOrPermission() async throws {
        // Sans entraînement lié.
        let writer = StubWorkoutHealthWriter()
        let fixture = TrainFixture(healthWriter: writer)
        let unlinked = try await linkedSession(fixture, workoutID: nil)
        let first = SessionDetailModel(environment: fixture.environment, sessionID: unlinked.id)
        await first.load()
        #expect(first.heartRate == nil && first.heartRateText == nil)
        #expect(!first.headerSpokenText.contains("Fréquence cardiaque"))
        // Un entraînement lié, mais aucune FC lisible (lecture refusée, aucun échantillon).
        let linked = try await linkedSession(fixture, workoutID: UUID())
        let second = SessionDetailModel(environment: fixture.environment, sessionID: linked.id)
        await second.load()
        #expect(second.heartRateText == nil)
        // Sans Apple Santé.
        let bare = TrainFixture()
        let session = try await linkedSession(bare, workoutID: UUID())
        let third = SessionDetailModel(environment: bare.environment, sessionID: session.id)
        await third.load()
        #expect(third.heartRateText == nil)
    }
}
