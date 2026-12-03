import Foundation
import PulseDomain
import PulseServices
import PulseWatchLink
import Testing

/// Un seul entraînement Santé par séance (spec V2c §5.6) : la montre l'écrit quand elle a mesuré toute la séance, l'iPhone
/// sinon ; la FC du compte rendu ne vit qu'en mémoire (§5.7).
struct WatchHealthHandoffTests {
    private let fixture = ActiveSessionFixture()
    private let writer = StubWorkoutHealthWriter()
    private let handoffs = InMemoryWatchHandoffStore()
    private let ended = TestClock.date("2026-11-02T08:55")
    private let heartRate = WorkoutHeartRateSummary(average: 118.25, max: 161.75)

    private var exporter: HealthWorkoutExporter {
        HealthWorkoutExporter(writer: writer, workouts: fixture.workouts, profiles: fixture.profiles,
                              measurements: InMemoryBodyMeasurementRepository(), calendar: TestClock.calendar)
    }

    private func makeHandoff() -> WatchHealthHandoff {
        let clock = fixture.clock
        return WatchHealthHandoff(exporter: exporter, writer: writer, workouts: fixture.workouts, store: handoffs,
                                  now: { clock.now })
    }

    /// Le push démarré à 8 h, la montre arrivée à `watchJoinedAt` (jamais sans date), une série validée, terminé à 8 h 55.
    private func finish(watchJoinedAt: String?, handoff: WatchHealthHandoff) async throws -> (ActiveSessionService, WorkoutSession) {
        try await fixture.seedHistory(LiveFixtures.rampingBench)
        let service = fixture.makeService(health: exporter, handoff: handoff)
        let live = try await service.start(ActiveSessionFixture.pushLaunch)
        if let watchJoinedAt {
            _ = await service.watchRequestedState(workout: .running(beganAt: TestClock.date(watchJoinedAt)))
        }
        let bench = live.exercises[0]
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        fixture.clock.set("2026-11-02T08:55")
        return (service, try await service.finish(overallRPE: 8, note: nil, endedAt: ended))
    }

    private func report(_ session: WorkoutSession, _ outcome: WatchWorkoutReport.Outcome,
                        heartRate: WorkoutHeartRateSummary? = nil) -> WatchWorkoutReport {
        WatchWorkoutReport(sessionID: session.id, outcome: outcome, averageHeartRate: heartRate?.average,
                           maxHeartRate: heartRate?.max)
    }

    private func storedHealthID(_ session: WorkoutSession) async throws -> String? {
        try await fixture.workouts.session(id: session.id)?.healthKitUUID
    }

    @Test func watchPresentFromTheStartWritesAndIPhoneDoesNot() async throws {
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:01", handoff: makeHandoff())
        #expect(saved.healthKitUUID == nil)
        #expect(try await storedHealthID(saved) == nil)
        #expect(await writer.saved.isEmpty)
        #expect(handoffs.all() == [WatchHandoff(sessionID: saved.id, endedAt: ended)])
        // La fin part quand même vers la montre : c'est elle qui écrira.
        guard case let .end(state) = await fixture.watch.calls.last else { Issue.record("fin attendue"); return }
        #expect(state?.ending == .finished(endedAt: ended))
    }

    @Test func lateJoinLetsTheIPhoneWrite() async throws {
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:06", handoff: makeHandoff())
        let id = try #require(saved.healthKitUUID)
        #expect(await writer.saved.keys.map(\.uuidString) == [id])
        #expect(handoffs.all().isEmpty)
        // La limite : 5 minutes pile délèguent encore, au-delà non ; sans montre, l'iPhone écrit.
        let handoff = makeHandoff()
        let start = saved.startedAt
        #expect(handoff.delegatesToWatch(saved, watchWorkoutBeganAt: nil) == false)
        #expect(handoff.delegatesToWatch(saved, watchWorkoutBeganAt: start.addingTimeInterval(5 * 60 + 1)) == false)
        #expect(handoffs.all().isEmpty)
        var unwritten = saved
        unwritten.healthKitUUID = nil
        #expect(handoff.delegatesToWatch(unwritten, watchWorkoutBeganAt: start.addingTimeInterval(5 * 60)))
        #expect(handoffs.all() == [WatchHandoff(sessionID: saved.id, endedAt: ended)])
    }

    @Test func withoutWatchFinishWritesAsToday() async throws {
        let (_, saved) = try await finish(watchJoinedAt: nil, handoff: makeHandoff())
        #expect(saved.healthKitUUID != nil)
        #expect(await writer.saved.count == 1)
        #expect(handoffs.all().isEmpty)
    }

    @Test func savedReportLinksTheWatchWorkout() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        let watchWorkout = UUID()
        let summary = await handoff.receive(report(saved, .saved(workoutID: watchWorkout), heartRate: heartRate))
        #expect(summary == heartRate)
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        #expect(await writer.saved.isEmpty)
        #expect(await writer.deleted.isEmpty)
        #expect(handoffs.all().isEmpty)
        // Le même compte rendu une seconde fois ne change rien.
        #expect(await handoff.receive(report(saved, .saved(workoutID: watchWorkout))) == nil)
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        #expect(await writer.deleted.isEmpty)
    }

    @Test func discardedReportMakesTheIPhoneWrite() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        _ = await handoff.receive(report(saved, .discarded))
        let written = try #require(await writer.saved.first)
        #expect(written.value.sessionID == saved.id && written.value.end == ended)
        #expect(try await storedHealthID(saved) == written.key.uuidString)
        #expect(handoffs.all().isEmpty)
    }

    @Test func lostReportIsCaughtUpByMetadataAfterAnHour() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        let watchWorkout = UUID()
        await writer.setWorkout(watchWorkout, forSession: saved.id)
        fixture.clock.set("2026-11-02T09:56")
        await handoff.catchUp()
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        #expect(await writer.saved.isEmpty)
        #expect(handoffs.all().isEmpty)
    }

    @Test func lostReportWithoutWatchWorkoutIsWrittenByTheIPhone() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        fixture.clock.set("2026-11-02T09:56")
        await handoff.catchUp()
        let written = try #require(await writer.saved.first)
        #expect(written.value.sessionID == saved.id)
        #expect(try await storedHealthID(saved) == written.key.uuidString)
        #expect(handoffs.all().isEmpty)
    }

    @Test func catchUpWaitsAnHour() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        fixture.clock.set("2026-11-02T09:54")
        await handoff.catchUp()
        #expect(try await storedHealthID(saved) == nil)
        #expect(await writer.saved.isEmpty)
        #expect(handoffs.all().count == 1)
        fixture.clock.set("2026-11-02T09:56")
        await handoff.catchUp()
        #expect(try await storedHealthID(saved) != nil)
        #expect(handoffs.all().isEmpty)
    }

    @Test func lateSavedReportReplacesTheIPhoneWorkout() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        fixture.clock.set("2026-11-02T10:00")
        await handoff.catchUp()
        let iPhoneWorkout = try #require(await writer.saved.keys.first)
        // La montre, restée hors de portée, rend compte bien après : son entraînement remplace celui de l'iPhone.
        let watchWorkout = UUID()
        _ = await handoff.receive(report(saved, .saved(workoutID: watchWorkout)))
        #expect(await writer.deleted == [iPhoneWorkout])
        #expect(await writer.saved.isEmpty)
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        _ = await handoff.receive(report(saved, .saved(workoutID: watchWorkout)))
        #expect(await writer.deleted == [iPhoneWorkout])
    }

    @Test func abandonedSessionNeverWritesAnything() async throws {
        try await fixture.seedHistory(LiveFixtures.rampingBench)
        let handoff = makeHandoff()
        let service = fixture.makeService(health: exporter, handoff: handoff)
        let live = try await service.start(ActiveSessionFixture.pushLaunch)
        _ = await service.watchRequestedState(workout: .running(beganAt: live.startedAt))
        let bench = live.exercises[0]
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        let abandoned = try await service.abandon(endedAt: ended)
        #expect(try await fixture.workouts.session(id: live.id)?.status == .abandoned)
        #expect(handoff.delegatesToWatch(abandoned, watchWorkoutBeganAt: live.startedAt) == false)
        _ = await handoff.receive(report(abandoned, .discarded))
        fixture.clock.set("2026-11-02T11:00")
        await handoff.catchUp()
        #expect(await writer.saved.isEmpty)
        #expect(try await storedHealthID(abandoned) == nil)
        #expect(handoffs.all().isEmpty)
    }

    @Test func deletedSessionDropsItsHandoff() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        try await fixture.workouts.delete(id: saved.id)
        await writer.setWorkout(UUID(), forSession: saved.id)
        fixture.clock.set("2026-11-02T11:00")
        await handoff.catchUp()
        #expect(handoffs.all().isEmpty)
        #expect(await writer.saved.isEmpty)
        #expect(try await fixture.workouts.session(id: saved.id) == nil)
    }

    @Test func unknownSessionReportIsIgnored() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        let stranger = WatchWorkoutReport(sessionID: UUID(), outcome: .discarded, averageHeartRate: 120, maxHeartRate: 150)
        #expect(await handoff.receive(stranger) == nil)
        #expect(await handoff.receive(WatchWorkoutReport(sessionID: UUID(), outcome: .saved(workoutID: UUID()),
                                                         averageHeartRate: nil, maxHeartRate: nil)) == nil)
        #expect(await writer.saved.isEmpty)
        #expect(handoffs.all() == [WatchHandoff(sessionID: saved.id, endedAt: ended)])
    }

    @Test func heartRateNeverReachesSnapshotOrSyncedSession() async throws {
        let handoff = makeHandoff()
        let (service, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        // Une nouvelle séance est en cours quand le compte rendu de la précédente arrive.
        fixture.clock.set("2026-11-02T18:00")
        _ = try await service.start(ActiveSessionFixture.pushLaunch)
        let snapshotBefore = try #require(try await fixture.store.load())
        let before = try #require(try await fixture.workouts.session(id: saved.id))
        let watchWorkout = UUID()
        #expect(await handoff.receive(report(saved, .saved(workoutID: watchWorkout), heartRate: heartRate)) == heartRate)
        let snapshotAfter = try #require(try await fixture.store.load())
        #expect(snapshotAfter == snapshotBefore)
        let reread = try #require(try await fixture.workouts.session(id: saved.id))
        var expected = before
        expected.healthKitUUID = watchWorkout.uuidString
        #expect(reread == expected)
        let session = try #require(String(bytes: try JSONEncoder().encode(reread), encoding: .utf8))
        let snapshot = try #require(String(bytes: snapshotAfter.payload, encoding: .utf8))
        for text in [session, snapshot] {
            #expect(!text.contains("118.25") && !text.contains("161.75"))
        }
    }

    @Test func userDefaultsStoreKeepsHandoffsAcrossInstances() throws {
        let suiteName = "fr.seonay.pulse.tests.watch-handoffs.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let first = WatchHandoff(sessionID: UUID(), endedAt: ended)
        let second = WatchHandoff(sessionID: UUID(), endedAt: ended.addingTimeInterval(60))
        let store = UserDefaultsWatchHandoffStore(suiteName: suiteName)
        store.add(first)
        store.add(second)
        // Une seconde passation pour la même séance remplace la première.
        store.add(WatchHandoff(sessionID: first.sessionID, endedAt: ended.addingTimeInterval(120)))
        let reopened = UserDefaultsWatchHandoffStore(suiteName: suiteName)
        #expect(Set(reopened.all().map(\.sessionID)) == [first.sessionID, second.sessionID])
        #expect(reopened.all().first { $0.sessionID == first.sessionID }?.endedAt == ended.addingTimeInterval(120))
        reopened.remove(first.sessionID)
        #expect(UserDefaultsWatchHandoffStore(suiteName: suiteName).all() == [second])
        #expect(UserDefaults(suiteName: suiteName)?.data(forKey: UserDefaultsWatchHandoffStore.key) != nil)
    }
}
