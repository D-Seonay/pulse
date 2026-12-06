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
    private let forwarder = RecordingWatchWorkoutDeletionForwarder()
    /// Le dépôt de l'exportateur et de la passation, au-dessus de celui du service : on peut en faire échouer les accès.
    private let repository: SwitchableWorkoutRepository
    private let ended = TestClock.date("2026-11-02T08:55")
    private let heartRate = WorkoutHeartRateSummary(average: 118.25, max: 161.75)

    init() {
        repository = SwitchableWorkoutRepository(inner: fixture.workouts)
    }

    private var exporter: HealthWorkoutExporter {
        HealthWorkoutExporter(writer: writer, workouts: repository, profiles: fixture.profiles,
                              measurements: InMemoryBodyMeasurementRepository(), calendar: TestClock.calendar,
                              watchDeletion: forwarder)
    }

    private func makeHandoff() -> WatchHealthHandoff {
        let clock = fixture.clock
        return WatchHealthHandoff(exporter: exporter, writer: writer, workouts: repository, store: handoffs,
                                  now: { clock.now })
    }

    /// Le push démarré à 8 h, la montre arrivée à `watchJoinedAt` (jamais sans date), une série validée, terminé à 8 h 55.
    private func finish(watchJoinedAt: String?, handoff: WatchHealthHandoff) async throws -> (ActiveSessionService, WorkoutSession) {
        try await fixture.seedHistory(LiveFixtures.rampingBench)
        let service = fixture.makeService(health: exporter, handoff: handoff)
        let live = try await service.start(ActiveSessionFixture.pushLaunch)
        if let watchJoinedAt {
            _ = try await service.watchRequestedState(workout: .running(beganAt: TestClock.date(watchJoinedAt)))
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
        var unwritten = saved
        unwritten.healthKitUUID = nil
        #expect(handoff.delegatesToWatch(unwritten, watchWorkoutBeganAt: nil) == false)
        #expect(handoff.delegatesToWatch(unwritten, watchWorkoutBeganAt: start.addingTimeInterval(5 * 60 + 1)) == false)
        #expect(handoffs.all().isEmpty)
        #expect(handoff.delegatesToWatch(unwritten, watchWorkoutBeganAt: start.addingTimeInterval(5 * 60)))
        #expect(handoffs.all() == [WatchHandoff(sessionID: saved.id, endedAt: ended)])
    }

    /// Une séance oubliée, close des heures plus tard à l'heure proposée : la montre a jeté son entraînement à l'oubli (compte
    /// rendu ignoré, la séance n'était pas encore enregistrée) et n'écrit plus si longtemps après la fin. L'iPhone écrit tout de
    /// suite, au lieu d'attendre le rattrapage.
    @Test func forgottenSessionClosedLateIsWrittenByTheIPhone() async throws {
        try await fixture.seedHistory(LiveFixtures.rampingBench)
        let handoff = makeHandoff()
        let service = fixture.makeService(health: exporter, handoff: handoff)
        let live = try await service.start(ActiveSessionFixture.pushLaunch)
        _ = try await service.watchRequestedState(workout: .running(beganAt: live.startedAt))
        let bench = live.exercises[0]
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        fixture.clock.set("2026-11-02T11:05")
        let forgotten = WatchWorkoutReport(sessionID: live.id, outcome: .discarded, averageHeartRate: nil, maxHeartRate: nil)
        #expect(await handoff.receive(forgotten) == nil)

        fixture.clock.set("2026-11-02T12:00")
        let suggested = try #require(await service.suggestedEnd())
        let saved = try await service.finish(overallRPE: 8, note: nil, endedAt: suggested)
        let id = try #require(saved.healthKitUUID)
        #expect(await writer.saved.keys.map(\.uuidString) == [id])
        #expect(handoffs.all().isEmpty)
        // Juste dans la fenêtre d'écriture de la montre, la passation reste possible.
        var unwritten = saved
        unwritten.healthKitUUID = nil
        unwritten.endedAt = fixture.clock.now.addingTimeInterval(-WatchHealthHandoff.watchWriteWindow)
        #expect(handoff.delegatesToWatch(unwritten, watchWorkoutBeganAt: live.startedAt))
        unwritten.endedAt = fixture.clock.now.addingTimeInterval(-WatchHealthHandoff.watchWriteWindow - 1)
        #expect(handoff.delegatesToWatch(unwritten, watchWorkoutBeganAt: live.startedAt) == false)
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
        _ = try await service.watchRequestedState(workout: .running(beganAt: live.startedAt))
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

    @Test func unknownSessionReportIsIgnored() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        let stranger = WatchWorkoutReport(sessionID: UUID(), outcome: .discarded, averageHeartRate: 120, maxHeartRate: 150)
        #expect(await handoff.receive(stranger) == nil)
        #expect(await writer.saved.isEmpty)
        #expect(await forwarder.forwarded.isEmpty)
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
}

/// Séance supprimée, Santé ou dépôt en échec : le système revient toujours à un seul entraînement relié, ou aucun.
extension WatchHealthHandoffTests {
    @Test func deletedSessionDropsItsHandoff() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        try await fixture.workouts.delete(id: saved.id)
        let watchWorkout = UUID()
        await writer.setWorkout(watchWorkout, forSession: saved.id)
        fixture.clock.set("2026-11-02T11:00")
        // Santé illisible : la passation attend, rien ne part.
        await writer.setFailsOnLookup(true)
        await handoff.catchUp()
        #expect(handoffs.all().count == 1)
        #expect(await forwarder.forwarded.isEmpty)
        // La séance n'existe plus : l'entraînement de la montre lui est renvoyé pour suppression, la passation disparaît.
        await writer.setFailsOnLookup(false)
        await handoff.catchUp()
        #expect(handoffs.all().isEmpty)
        #expect(await forwarder.forwarded == [watchWorkout])
        #expect(await writer.saved.isEmpty)
        #expect(try await fixture.workouts.session(id: saved.id) == nil)
    }

    @Test func savedReportForADeletedSessionDeletesTheWatchWorkout() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        try await fixture.workouts.delete(id: saved.id)
        let watchWorkout = UUID()
        #expect(await handoff.receive(report(saved, .saved(workoutID: watchWorkout), heartRate: heartRate)) == nil)
        #expect(await forwarder.forwarded == [watchWorkout])
        #expect(handoffs.all().isEmpty)
        #expect(try await fixture.workouts.session(id: saved.id) == nil)
    }

    @Test func failedHealthLookupKeepsTheHandoff() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        let watchWorkout = UUID()
        await writer.setWorkout(watchWorkout, forSession: saved.id)
        await writer.setFailsOnLookup(true)
        fixture.clock.set("2026-11-02T10:00")
        // iPhone verrouillé : une recherche ratée ne vaut pas « la montre n'a rien écrit ».
        await handoff.catchUp()
        #expect(await writer.saved.isEmpty)
        #expect(try await storedHealthID(saved) == nil)
        #expect(handoffs.all().count == 1)
        await writer.setFailsOnLookup(false)
        await handoff.catchUp()
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        #expect(await writer.saved.isEmpty)
        #expect(handoffs.all().isEmpty)
    }

    @Test func failedIPhoneDeleteIsRetriedByTheCatchUp() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        fixture.clock.set("2026-11-02T10:00")
        await handoff.catchUp()
        let iPhoneWorkout = try #require(await writer.saved.keys.first)
        await writer.setFailsOnDelete(true)
        let watchWorkout = UUID()
        _ = await handoff.receive(report(saved, .saved(workoutID: watchWorkout)))
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        #expect(await writer.saved.keys.first == iPhoneWorkout)
        #expect(handoffs.all().map(\.replacedWorkoutID) == [iPhoneWorkout])
        await writer.setFailsOnDelete(false)
        await handoff.catchUp()
        #expect(await writer.deleted == [iPhoneWorkout])
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        #expect(handoffs.all().isEmpty)
    }

    @Test func failedLinkIsRetriedWithTheKnownWatchWorkout() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        fixture.clock.set("2026-11-02T10:00")
        await handoff.catchUp()
        let iPhoneWorkout = try #require(await writer.saved.keys.first)
        // Les deux entraînements portent la séance en métadonnée : la recherche rendrait celui de l'iPhone.
        await writer.setWorkout(iPhoneWorkout, forSession: saved.id)
        await repository.setFailsOnSave(true)
        let watchWorkout = UUID()
        _ = await handoff.receive(report(saved, .saved(workoutID: watchWorkout)))
        #expect(try await storedHealthID(saved) == iPhoneWorkout.uuidString)
        #expect(await writer.deleted.isEmpty)
        #expect(handoffs.all().map(\.watchWorkoutID) == [watchWorkout])
        await repository.setFailsOnSave(false)
        await handoff.catchUp()
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        #expect(await writer.deleted == [iPhoneWorkout])
        #expect(handoffs.all().isEmpty)
    }

    @Test func failedSessionReadKeepsTheReportForLater() async throws {
        let handoff = makeHandoff()
        let (_, saved) = try await finish(watchJoinedAt: "2026-11-02T08:00", handoff: handoff)
        await repository.setFailsOnRead(true)
        let watchWorkout = UUID()
        _ = await handoff.receive(report(saved, .saved(workoutID: watchWorkout)))
        #expect(await forwarder.forwarded.isEmpty)
        #expect(handoffs.all().map(\.watchWorkoutID) == [watchWorkout])
        // Un compte rendu en attente se rejoue sans attendre l'heure du rattrapage.
        await repository.setFailsOnRead(false)
        await handoff.catchUp()
        #expect(try await storedHealthID(saved) == watchWorkout.uuidString)
        #expect(handoffs.all().isEmpty)
    }
}
