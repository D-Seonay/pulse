import Foundation
@testable import PlanningFeature
import PulseDomain
import PulseServices
import Testing

/// An activity logged by hand, in Planning: its row, its detail and its deletion.
@MainActor
struct ActivityDetailActivityTests {
    private func logPilates(_ fixture: PlanningFixture, day: Int = 17) async throws -> WorkoutSession {
        let start = PlanningClock.date(day: day, hour: 7)
        let session = WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(3_600), kind: .activity, source: .pulse,
                                     status: .completed, title: "Pilates", overallRPE: 2, durationMinutes: 60,
                                     activityType: .pilates, createdAt: start, updatedAt: start)
        try await fixture.workouts.save(session)
        return session
    }

    @Test func theDetailShowsTheActivityAndDeletesIt() async throws {
        let fixture = PlanningFixture()
        let pilates = try await logPilates(fixture)
        let model = ActivityDetailModel(environment: fixture.environment, sessionID: pilates.id)
        await model.load()
        #expect(model.title == "Pilates" && model.isDeletable)
        #expect(model.originText == "Cette activité a été notée dans Pulse.")
        #expect(model.metrics.first?.label == "Durée" && model.metrics.first?.value == "1 h")

        try await model.delete()
        #expect(model.session == nil)
        #expect(try await fixture.workouts.session(id: pilates.id) == nil)
    }

    @Test func aRunCannotBeDeletedFromItsDetail() async throws {
        let fixture = PlanningFixture()
        let run = try await fixture.log(day: 16, hour: 7, kind: .run, meters: 5_000, source: .appleHealth)
        let model = ActivityDetailModel(environment: fixture.environment, sessionID: run.id)
        await model.load()
        #expect(!model.isDeletable)
        try await model.delete()
        #expect(try await fixture.workouts.session(id: run.id) != nil)
    }

    @Test func anActivityDayOpensItsDetailAndShowsItsDuration() async throws {
        let fixture = PlanningFixture()
        let pilates = try await logPilates(fixture)
        #expect(PlanningDestination.detail(of: [(id: pilates.id, kind: .activity)]) == .activity(pilates.id))
        #expect(PlanningText.result(of: pilates) == "1 h")
        #expect(PlanningText.result(of: pilates, spoken: true) == "1 heure")
    }
}
