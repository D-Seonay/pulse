import Foundation
import PulseDomain
@testable import PulseServices
import Testing

/// Le son des records ne relit pas l'historique de l'exercice à chaque série validée (#291) : il est lu une fois par séance et
/// par exercice, puis gardé.
struct ActiveSessionRecordHistoryTests {
    private typealias Fix = FinishFixtures

    private let clock = MutableClock("2026-11-02T08:45")
    private let memory = InMemoryWorkoutRepository()
    private let reads: ReadCountingWorkoutRepository
    private let store = InMemoryActiveSessionStore()

    init() {
        reads = ReadCountingWorkoutRepository(inner: memory)
    }

    private func service() -> ActiveSessionService {
        let clock = clock
        let userExercises = InMemoryUserExerciseRepository()
        let records = RecordsService(workouts: reads, records: InMemoryPersonalRecordRepository(), userExercises: userExercises,
                                     library: .bundled, now: { clock.now })
        return ActiveSessionService(store: store, workouts: reads, profiles: InMemoryProfileRepository(),
                                    settings: InMemoryExerciseSettingsRepository(), userExercises: userExercises, records: records,
                                    library: .bundled, restNotifier: StubRestTimerNotifier(),
                                    activity: StubSessionActivityController(), calendar: TestClock.calendar, now: { clock.now })
    }

    private func seedBench(_ weightKg: Double, _ reps: Int) async throws {
        let day = TestClock.date("2026-10-26T08:00")
        try await memory.save(WorkoutSession(startedAt: day, kind: .strength, source: .pulse, status: .completed, title: "Push",
                                             sets: [LiveFixtures.done(LiveFixtures.bench, weightKg, reps)], createdAt: day,
                                             updatedAt: day))
    }

    @Test func theHistoryIsReadOncePerSessionAndExercise() async throws {
        try await seedBench(70, 5)
        let service = service()
        let sets = [Fix.set(65, 5, at: "2026-11-02T08:20"), Fix.set(72.5, 5, at: "2026-11-02T08:40"),
                    Fix.set(75, 5, at: "2026-11-02T08:44")]
        // La séance telle que l'écran la passe après chaque série validée.
        var session = Fix.session([Fix.bench([sets[0]])])
        let first = await service.beatsRecord(set: sets[0].id, in: session)
        session.exercises = [Fix.bench(Array(sets.prefix(2)))]
        let second = await service.beatsRecord(set: sets[1].id, in: session)
        session.exercises = [Fix.bench(sets)]
        let third = await service.beatsRecord(set: sets[2].id, in: session)
        #expect([first, second, third] == [false, true, true])
        #expect(await reads.exerciseReads == [[LiveFixtures.bench]])

        // Une autre séance relit son historique.
        let next = Fix.session([Fix.bench(Array(sets.prefix(2)))])
        let again = await service.beatsRecord(set: sets[1].id, in: next)
        #expect(again)
        #expect(await reads.exerciseReads.count == 2)
    }

    /// Une longue séance relit l'historique au-delà de `recordHistoryLifetime` : une séance importée ou modifiée entre-temps
    /// compte pour les records suivants.
    @Test func aLongSessionReadsTheHistoryAgain() async throws {
        try await seedBench(70, 5)
        let service = service()
        let sets = [Fix.set(72.5, 5, at: "2026-11-02T08:40")]
        let session = Fix.session([Fix.bench(sets)])
        _ = await service.beatsRecord(set: sets[0].id, in: session)
        clock.set(date: clock.now.addingTimeInterval(ActiveSessionService.recordHistoryLifetime - 1))
        _ = await service.beatsRecord(set: sets[0].id, in: session)
        #expect(await reads.exerciseReads.count == 1)
        clock.set(date: clock.now.addingTimeInterval(2))
        _ = await service.beatsRecord(set: sets[0].id, in: session)
        #expect(await reads.exerciseReads.count == 2)
    }

    /// Terminer ou abandonner la séance vide l'historique gardé.
    @Test func endingTheSessionForgetsTheHistory() async throws {
        try await seedBench(70, 5)
        let service = service()
        let sets = [Fix.set(72.5, 5, at: "2026-11-02T08:40")]
        let session = Fix.session([Fix.bench(sets)])
        try await store.save(ActiveSessionSnapshot(id: session.id, startedAt: session.startedAt, updatedAt: session.lastActionAt,
                                                   payload: try session.encoded()))
        _ = await service.beatsRecord(set: sets[0].id, in: session)
        let keptDuring = service.recordHistory.withLock { !$0.isEmpty }
        _ = try await service.abandon(endedAt: clock.now)
        let keptAfter = service.recordHistory.withLock { !$0.isEmpty }
        #expect(keptDuring && !keptAfter)
    }
}
