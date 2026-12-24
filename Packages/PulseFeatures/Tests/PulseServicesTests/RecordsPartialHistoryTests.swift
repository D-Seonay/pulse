import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// On a new iPhone, the first iCloud import brings the history in pieces (#275). As long as a set a record depends on is
/// missing, and at most 30 days after it was seen missing, the recompute touches neither the records nor the marks of its
/// exercise: it does not remove the record, and does not invent one on the incomplete history. The other exercises are
/// recomputed normally.
struct RecordsPartialHistoryTests {
    /// A session repository where some sets are « pas encore arrivées ».
    private actor PartialWorkouts: WorkoutRepository {
        let inner = InMemoryWorkoutRepository()
        private var notArrived: Set<UUID> = []

        func setNotArrived(_ ids: Set<UUID>) { notArrived = ids }

        func sessions(from: Date, to: Date) async throws -> [WorkoutSession] { try await inner.sessions(from: from, to: to) }
        func session(id: UUID) async throws -> WorkoutSession? { try await inner.session(id: id) }
        func save(_ session: WorkoutSession) async throws { try await inner.save(session) }
        func delete(id: UUID) async throws { try await inner.delete(id: id) }
        func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
            try await inner.lastSets(for: exercise, startedBefore: date)
        }
        func missingSets(among ids: Set<UUID>) async throws -> Set<UUID> { ids.intersection(notArrived) }
    }

    /// A clock that a test advances.
    private final class Clock: Sendable {
        private let date = Mutex(TestClock.date("2026-11-02T09:00"))
        var now: Date { date.withLock { $0 } }
        func advance(days: Int) { date.withLock { $0 = $0.addingTimeInterval(Double(days) * 86_400) } }
    }

    private let workouts = PartialWorkouts()
    private let records = InMemoryPersonalRecordRepository()
    private let clock = Clock()
    private let missingLog = InMemoryMissingSetLog()
    private let service: RecordsService
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let squat = ExerciseReference.content(id: "back-squat-barbell")

    init() {
        let clock = clock
        service = RecordsService(workouts: workouts, records: records, userExercises: InMemoryUserExerciseRepository(),
                                 library: .bundled, now: { clock.now }, missingSets: missingLog)
    }

    private func session(_ start: String, _ exercise: ExerciseReference, weight: Double) -> WorkoutSession {
        let set = WorkoutSet(order: 0, exercise: exercise, exerciseName: "Exercice", setType: .working, actualWeightKg: weight,
                             actualReps: 5)
        return WorkoutSession(startedAt: TestClock.date(start), kind: .strength, source: .pulse, status: .completed, title: "Séance",
                              sets: [set], createdAt: .t0, updatedAt: .t0)
    }

    /// A at 60 kg then B at 70 kg, records computed on the other device; here, B has not arrived yet.
    private func recordsOfBThenBMissing() async throws -> (first: WorkoutSession, missing: WorkoutSession) {
        let first = session("2026-10-20T07:00", bench, weight: 60)
        let missing = session("2026-10-22T07:00", bench, weight: 70)
        for seeded in [first, missing] { try await workouts.save(seeded) }
        _ = try await service.recomputeAll()
        try await workouts.inner.delete(id: missing.id)
        await workouts.setNotArrived(Set(missing.sets.map(\.id)))
        return (first, missing)
    }

    @Test func aFullRecomputeKeepsTheRecordsOfSetsNotYetArrived() async throws {
        let (_, missing) = try await recordsOfBThenBMissing()
        let before = try await records.records(for: nil)
        #expect(before.contains { $0.sessionID == missing.id })

        _ = try await service.recomputeAll()
        #expect(try await records.records(for: nil) == before)
    }

    /// A at 60 kg, B at 70 kg missing, C at 65 kg: C does not become a record, neither in the records nor in its marks.
    @Test func noRecordIsFoundedOnAPartialHistory() async throws {
        let (_, missing) = try await recordsOfBThenBMissing()
        let third = session("2026-10-25T07:00", bench, weight: 65)
        try await workouts.save(third)
        let before = try await records.records(for: bench)

        _ = try await service.recomputeAll()
        #expect(try await records.records(for: bench) == before)
        #expect(try await !records.records(for: bench).contains { $0.sessionID == third.id })
        #expect(try await workouts.session(id: third.id)?.sets.map(\.isPersonalRecord) == [false])
        #expect(before.contains { $0.sessionID == missing.id })
    }

    /// The end of a session (recompute limited to its exercises) follows the same rule.
    @Test func aScopedRecomputeWaitsForTheMissingSetsToo() async throws {
        let (_, missing) = try await recordsOfBThenBMissing()
        let before = try await records.records(for: bench)
        let third = session("2026-11-01T07:00", bench, weight: 65)
        try await workouts.save(third)

        _ = try await service.recompute(exercises: [bench])
        #expect(try await records.records(for: bench) == before)
        #expect(try await workouts.session(id: third.id)?.sets.map(\.isPersonalRecord) == [false])
        #expect(before.contains { $0.sessionID == missing.id })
    }

    /// Once the set has arrived, the next recompute goes back to the common rule.
    @Test func theRecordsAreRecomputedOnceTheSetsArrive() async throws {
        let (_, missing) = try await recordsOfBThenBMissing()
        let third = session("2026-10-25T07:00", bench, weight: 65)
        try await workouts.save(third)
        _ = try await service.recomputeAll()

        try await workouts.save(missing)
        await workouts.setNotArrived([])
        _ = try await service.recomputeAll()
        let after = try await records.records(for: bench)
        #expect(after.contains { $0.sessionID == missing.id && $0.kind == .maxWeight && $0.value == 70 })
        #expect(!after.contains { $0.sessionID == third.id && $0.kind == .maxWeight })
    }

    /// A set that never arrives (deleted elsewhere without a trace) is awaited at most 30 days: its record goes, and the
    /// exercise is recomputed on what is there.
    @Test func aSetThatNeverArrivesIsAwaitedThirtyDaysAtMost() async throws {
        let (_, missing) = try await recordsOfBThenBMissing()
        let third = session("2026-10-25T07:00", bench, weight: 65)
        try await workouts.save(third)
        _ = try await service.recomputeAll()   // la série est vue manquante maintenant
        clock.advance(days: 29)
        _ = try await service.recomputeAll()
        #expect(try await records.records(for: bench).contains { $0.sessionID == missing.id })

        clock.advance(days: 2)
        _ = try await service.recomputeAll()
        let after = try await records.records(for: bench)
        #expect(!after.contains { $0.sessionID == missing.id })
        #expect(after.contains { $0.sessionID == third.id })
        #expect(try await workouts.session(id: third.id)?.sets.map(\.isPersonalRecord) == [true])
    }

    /// A record kept for lack of a set does not stop the other exercises from being recomputed.
    @Test func otherExercisesAreRecomputedNormally() async throws {
        _ = try await recordsOfBThenBMissing()
        let squatSession = session("2026-10-25T07:00", squat, weight: 100)
        try await workouts.save(squatSession)

        _ = try await service.recomputeAll()
        #expect(try await records.records(for: squat).allSatisfy { $0.sessionID == squatSession.id })
        #expect(try await !records.records(for: squat).isEmpty)
    }

    /// With no missing set, nothing changes: the deleted session loses its records, as before.
    @Test func aDeletedSessionStillLosesItsRecords() async throws {
        let first = session("2026-10-20T07:00", bench, weight: 60)
        let later = session("2026-10-22T07:00", bench, weight: 70)
        for seeded in [first, later] { try await workouts.save(seeded) }
        _ = try await service.recomputeAll()
        try await workouts.delete(id: later.id)

        _ = try await service.recomputeAll()
        let all = try await records.records(for: nil)
        #expect(!all.contains { $0.sessionID == later.id })
        #expect(all.contains { $0.sessionID == first.id })
    }

    /// The dates of the awaited sets survive in the preferences suite.
    @Test func theMissingSetLogIsKeptInThePreferences() {
        let suite = "RecordsPartialHistoryTests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let id = UUID()
        let date = TestClock.date("2026-11-02T09:00")
        UserDefaultsMissingSetLog(suiteName: suite).setFirstSeen([id: date])
        #expect(UserDefaultsMissingSetLog(suiteName: suite).firstSeen() == [id: date])
    }
}
