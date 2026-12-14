import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// Sur un nouvel iPhone, le premier import iCloud apporte l'historique par morceaux (#275). Tant qu'une série dont un record
/// dépend manque, et au plus 30 jours après qu'elle a été vue manquante, le recalcul ne touche ni aux records ni aux marques
/// de son exercice : il ne retire pas le record, et n'en invente pas sur l'historique incomplet. Les autres exercices se
/// recalculent normalement.
struct RecordsPartialHistoryTests {
    /// Un dépôt de séances dont certaines séries ne sont « pas encore arrivées ».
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

    /// Une horloge qu'un test avance.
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

    /// A 60 kg puis B 70 kg, records calculés sur l'autre appareil ; ici, B n'est pas encore arrivée.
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

    /// A 60 kg, B 70 kg absente, C 65 kg : C ne devient pas un record, ni dans les records ni dans ses marques.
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

    /// La fin d'une séance (recalcul limité à ses exercices) suit la même règle.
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

    /// Une fois la série arrivée, le recalcul suivant reprend la règle commune.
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

    /// Une série qui n'arrive jamais (supprimée ailleurs sans laisser de trace) n'est pas attendue plus de 30 jours : son record
    /// part, et l'exercice se recalcule sur ce qui est là.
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

    /// Un record gardé faute de série n'empêche pas les autres exercices de se recalculer.
    @Test func otherExercisesAreRecomputedNormally() async throws {
        _ = try await recordsOfBThenBMissing()
        let squatSession = session("2026-10-25T07:00", squat, weight: 100)
        try await workouts.save(squatSession)

        _ = try await service.recomputeAll()
        #expect(try await records.records(for: squat).allSatisfy { $0.sessionID == squatSession.id })
        #expect(try await !records.records(for: squat).isEmpty)
    }

    /// Sans série manquante, rien ne change : la séance supprimée perd ses records, comme avant.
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

    /// Les dates des séries attendues survivent dans la suite de préférences.
    @Test func theMissingSetLogIsKeptInThePreferences() {
        let suite = "RecordsPartialHistoryTests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let id = UUID()
        let date = TestClock.date("2026-11-02T09:00")
        UserDefaultsMissingSetLog(suiteName: suite).setFirstSeen([id: date])
        #expect(UserDefaultsMissingSetLog(suiteName: suite).firstSeen() == [id: date])
    }
}
