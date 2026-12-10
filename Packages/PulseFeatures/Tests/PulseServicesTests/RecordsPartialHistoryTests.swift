import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// Sur un nouvel iPhone, le premier import iCloud apporte l'historique par morceaux (#275) : un recalcul des records fait
/// pendant ce temps ne retire pas un record dont la série n'est pas encore arrivée. Il retire toujours celui d'une série
/// présente, supprimée ou qui n'est plus un record.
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

    private let workouts = PartialWorkouts()
    private let records = InMemoryPersonalRecordRepository()
    private let service: RecordsService
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let squat = ExerciseReference.content(id: "back-squat-barbell")

    init() {
        let now = TestClock.date("2026-11-02T09:00")
        service = RecordsService(workouts: workouts, records: records, userExercises: InMemoryUserExerciseRepository(),
                                 library: .bundled, now: { now })
    }

    private func session(_ start: String, _ exercise: ExerciseReference, weight: Double) -> WorkoutSession {
        let set = WorkoutSet(order: 0, exercise: exercise, exerciseName: "Exercice", setType: .working, actualWeightKg: weight,
                             actualReps: 5)
        return WorkoutSession(startedAt: TestClock.date(start), kind: .strength, source: .pulse, status: .completed, title: "Séance",
                              sets: [set], createdAt: .t0, updatedAt: .t0)
    }

    /// Les records de la séance de 70 kg, calculés sur l'autre appareil, puis un historique où il ne reste que la première.
    private func recordsOfALaterSessionThenPartialHistory() async throws -> (first: WorkoutSession, later: WorkoutSession) {
        let first = session("2026-10-20T07:00", bench, weight: 60)
        let later = session("2026-10-22T07:00", bench, weight: 70)
        for seeded in [first, later] { try await workouts.save(seeded) }
        _ = try await service.recomputeAll()
        try await workouts.inner.delete(id: later.id)
        return (first, later)
    }

    @Test func aFullRecomputeKeepsTheRecordsOfSetsNotYetArrived() async throws {
        let (_, later) = try await recordsOfALaterSessionThenPartialHistory()
        let before = try await records.records(for: nil).filter { $0.sessionID == later.id }
        #expect(!before.isEmpty)
        await workouts.setNotArrived(Set(later.sets.map(\.id)))

        _ = try await service.recomputeAll()
        let after = try await records.records(for: nil).filter { $0.sessionID == later.id }
        #expect(after.map(\.id).sorted() == before.map(\.id).sorted())
    }

    /// La séance est bien là, supprimée : ses records partent, comme avant.
    @Test func aFullRecomputeStillRetiresTheRecordsOfADeletedSession() async throws {
        let (first, later) = try await recordsOfALaterSessionThenPartialHistory()
        _ = try await service.recomputeAll()
        let all = try await records.records(for: nil)
        #expect(!all.contains { $0.sessionID == later.id })
        #expect(all.contains { $0.sessionID == first.id })
    }

    /// Le recalcul d'une séance qui s'ajoute (fin de séance) suit la même règle pour ses exercices.
    @Test func aScopedRecomputeKeepsTheRecordsOfSetsNotYetArrived() async throws {
        let (_, later) = try await recordsOfALaterSessionThenPartialHistory()
        let before = try await records.records(for: bench).filter { $0.sessionID == later.id }
        await workouts.setNotArrived(Set(later.sets.map(\.id)))
        try await workouts.save(session("2026-11-01T07:00", bench, weight: 65))

        _ = try await service.recompute(exercises: [bench])
        let after = try await records.records(for: bench).filter { $0.sessionID == later.id }
        #expect(after.map(\.id).sorted() == before.map(\.id).sorted())
    }

    /// Un record gardé faute de série n'empêche pas les autres exercices de se recalculer.
    @Test func otherExercisesAreRecomputedNormally() async throws {
        let (_, later) = try await recordsOfALaterSessionThenPartialHistory()
        await workouts.setNotArrived(Set(later.sets.map(\.id)))
        let squatSession = session("2026-10-25T07:00", squat, weight: 100)
        try await workouts.save(squatSession)

        _ = try await service.recomputeAll()
        #expect(try await records.records(for: squat).allSatisfy { $0.sessionID == squatSession.id })
        #expect(try await !records.records(for: squat).isEmpty)
    }
}
