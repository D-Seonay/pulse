import Foundation
import PulseDomain
import PulseServices
import Testing

/// A session started, finished or abandoned in usage statistics: the mode, the kind and bucketed counts, never a weight, a
/// title or a note.
struct ActiveSessionAnalyticsTests {
    private typealias Fix = FinishFixtures
    private let fixture = ActiveSessionFixture()
    private let ended = TestClock.date("2026-11-02T08:55")

    @Test func startingARoutineIsReported() async throws {
        _ = try await fixture.startPush()
        #expect(fixture.analytics.events == [.workoutStarted(past: false, fromProgram: true)])
    }

    @Test func finishingReportsBucketedCountsOnly() async throws {
        let live = Fix.session([Fix.bench(Fix.benchSets(), note: "Prise serrée"), Fix.pecDeck([Fix.set(40, 10)])])
        let service = try await fixture.resume(live)
        let saved = try await service.finish(overallRPE: 8, note: "Bonne séance", endedAt: ended)

        #expect(saved.sets.count == 3)
        #expect(fixture.analytics.events == [.workoutCompleted(past: false, exercises: 1, sets: 3)])
        #expect(fixture.analytics.events.first?.data == ["mode": .string("live"), "exercises": .string("1-3"),
                                                         "sets": .string("1-9")])
    }

    @Test func abandoningIsReported() async throws {
        let (service, _) = try await fixture.startPush()
        _ = try await service.abandon(endedAt: ended)
        #expect(fixture.analytics.names == ["workout-started", "workout-abandoned"])
        #expect(fixture.analytics.events.last?.data == ["mode": .string("live")])
    }
}
