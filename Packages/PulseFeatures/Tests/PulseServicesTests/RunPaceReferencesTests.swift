import Foundation
import PulseDomain
import PulseServices
import Testing

/// D'où vient l'allure cible : les segments du cache et les sorties entières des 180 derniers jours.
struct RunPaceReferencesTests {
    private let now = TestClock.date("2026-12-08T07:00")

    private func run(daysAgo: Int, meters: Double?, minutes: Double?, kind: SessionKind = .run,
                     status: SessionStatus = .completed) -> WorkoutSession {
        let start = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        return WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval((minutes ?? 0) * 60), kind: kind, source: .pulse,
                              status: status, title: "Course", durationMinutes: minutes, distanceMeters: meters, createdAt: start,
                              updatedAt: start)
    }

    @Test func effortsAreTheCachedSegmentsAndTheWholeRun() {
        let long = run(daysAgo: 3, meters: 12_000, minutes: 66)
        let segments = [long.id: RunBestEfforts(id: long.id, efforts: [RunBestEffort(meters: 5_000, seconds: 1_620),
                                                                         RunBestEffort(meters: 10_000, seconds: 3_300)])]
        let efforts = RunPaceReferences.efforts(sessions: [long], segments: segments)
        #expect(efforts == [RunPaceEffort(meters: 5_000, seconds: 1_620, date: long.startedAt),
                            RunPaceEffort(meters: 10_000, seconds: 3_300, date: long.startedAt),
                            RunPaceEffort(meters: 12_000, seconds: 3_960, date: long.startedAt)])
    }

    @Test func onlyCompletedRunsWithDistanceAndDurationCount() {
        let sessions = [run(daysAgo: 1, meters: 5_000, minutes: 25, kind: .strength),
                        run(daysAgo: 1, meters: 5_000, minutes: 25, status: .abandoned),
                        run(daysAgo: 1, meters: nil, minutes: 30),
                        run(daysAgo: 1, meters: 5_000, minutes: nil)]
        #expect(RunPaceReferences.efforts(sessions: sessions, segments: [:]).isEmpty)
    }

    @Test func bestReadsRecentRunsAndTheSegmentCache() async throws {
        let workouts = InMemoryWorkoutRepository()
        let easy = run(daysAgo: 10, meters: 8_000, minutes: 48)
        let tempo = run(daysAgo: 40, meters: 10_000, minutes: 55)
        let old = run(daysAgo: 200, meters: 5_000, minutes: 20)
        for session in [easy, tempo, old] { try await workouts.save(session) }
        // Sans cache : la sortie de 10 km à 5:30/km ramenée à 5 km (≈ 26:22) bat la sortie facile de 8 km.
        let whole = try #require(await RunPaceReferences.best(workouts: workouts, store: nil, now: now, calendar: TestClock.calendar))
        #expect(whole == RunPaceEffort(meters: 10_000, seconds: 3_300, date: tempo.startedAt))
        // Le meilleur 5 km de la sortie de 10 km, dans le cache, est plus rapide encore ; le 5 km de 200 jours ne compte pas.
        let store = InMemoryRunBestEffortStore([RunBestEfforts(id: tempo.id, efforts: [RunBestEffort(meters: 5_000, seconds: 1_530)])])
        let best = await RunPaceReferences.best(workouts: workouts, store: store, now: now, calendar: TestClock.calendar)
        #expect(best == RunPaceEffort(meters: 5_000, seconds: 1_530, date: tempo.startedAt))
        #expect(await RunPaceReferences.best(workouts: InMemoryWorkoutRepository(), store: store, now: now,
                                             calendar: TestClock.calendar) == nil)
    }
}
