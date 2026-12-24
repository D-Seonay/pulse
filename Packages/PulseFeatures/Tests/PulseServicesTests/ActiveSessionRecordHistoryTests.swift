import Foundation
import PulseDomain
@testable import PulseServices
import Testing

/// The record sound does not reread the exercise history at every validated set (#291): it is read once per session and per
/// exercise, then kept.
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
        // The session as the screen passes it after each validated set.
        var session = Fix.session([Fix.bench([sets[0]])])
        let first = await service.beatsRecord(set: sets[0].id, in: session)
        session.exercises = [Fix.bench(Array(sets.prefix(2)))]
        let second = await service.beatsRecord(set: sets[1].id, in: session)
        session.exercises = [Fix.bench(sets)]
        let third = await service.beatsRecord(set: sets[2].id, in: session)
        #expect([first, second, third] == [false, true, true])
        #expect(await reads.exerciseReads == [[LiveFixtures.bench]])

        // Another session reads its history again.
        let next = Fix.session([Fix.bench(Array(sets.prefix(2)))])
        let again = await service.beatsRecord(set: sets[1].id, in: next)
        #expect(again)
        #expect(await reads.exerciseReads.count == 2)
    }

    /// A long session rereads the history after `recordHistoryLifetime`: a session imported or edited in the meantime counts for the
    /// next records.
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

    /// Finishing or abandoning the session empties the kept history.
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
