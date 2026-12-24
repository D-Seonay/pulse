import Foundation
import PulseDomain
import PulseServices
import Testing

/// A max done at a hard RPE is confirmed once (issue #149): the session before « la dernière fois » is looked for outside deload, even
/// behind more deload sessions than the break reads.
struct ActiveSessionConfirmationTests {
    private let bench = LiveFixtures.bench
    private let deload = SessionAdjustment(kind: .deload, reason: "Semaine de décharge", value: 0.4)

    private func save(_ day: String, _ sets: [WorkoutSet], applied: [SessionAdjustment] = [],
                      in fixture: ActiveSessionFixture) async throws {
        let date = TestClock.date(day)
        try await fixture.workouts.save(WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed,
                                                       title: "Push", appliedAdjustments: applied, sets: sets, createdAt: date,
                                                       updatedAt: date))
    }

    /// Three bench sets of `weightKg` × `reps`, the last one at RPE `rpe`.
    private func sets(_ weightKg: Double, _ reps: Int, rpe: Double? = nil) -> [WorkoutSet] {
        (0..<3).map { index in
            var set = LiveFixtures.done(bench, weightKg, reps, order: index)
            set.rpe = index == 2 ? rpe : nil
            return set
        }
    }

    @Test func aMaximumAlreadyConfirmedGoesUpAfterThreeDeloadSessions() async throws {
        // 80 × 12 at RPE 9 twice in a row: confirmed. Then three deload sessions with the bench. The session before « la dernière
        // fois » falls outside the three sessions the break reads, but the confirmation is kept: the load goes up.
        let fixture = ActiveSessionFixture()
        try await save("2026-10-12T18:00", sets(80, 12, rpe: 9), in: fixture)
        try await save("2026-10-19T18:00", sets(80, 12, rpe: 9), in: fixture)
        for day in ["2026-10-26T18:00", "2026-10-28T18:00", "2026-10-30T18:00"] {
            try await save(day, sets(72.5, 8), applied: [deload], in: fixture)
        }
        let launch = LiveFixtures.launch(LiveFixtures.day([LiveFixtures.exercise(bench)]), .normal)
        let session = try await fixture.makeService().start(launch)
        let working = session.exercises[0].sets.filter { $0.setType != .warmup }
        #expect(working.map(\.proposed.weightKg) == [82.5, 82.5, 82.5])
        #expect(session.exercises[0].dayNote?.contains("pour confirmer") != true)
    }
}
