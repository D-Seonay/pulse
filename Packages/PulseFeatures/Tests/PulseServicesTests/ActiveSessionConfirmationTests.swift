import Foundation
import PulseDomain
import PulseServices
import Testing

/// Un maximum fait à un RPE dur se confirme une fois (issue #149) : la séance d'avant « la dernière fois » se cherche hors
/// décharge, même derrière plus de séances de décharge que n'en lit la pause.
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

    /// Trois séries de bench `weightKg` × `reps`, la dernière au RPE `rpe`.
    private func sets(_ weightKg: Double, _ reps: Int, rpe: Double? = nil) -> [WorkoutSet] {
        (0..<3).map { index in
            var set = LiveFixtures.done(bench, weightKg, reps, order: index)
            set.rpe = index == 2 ? rpe : nil
            return set
        }
    }

    @Test func aMaximumAlreadyConfirmedGoesUpAfterThreeDeloadSessions() async throws {
        // 80 × 12 à RPE 9 deux fois de suite : confirmé. Puis trois séances de décharge avec le bench. La séance d'avant « la
        // dernière fois » sort des trois séances que lit la pause, mais la confirmation est acquise : la charge monte.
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
