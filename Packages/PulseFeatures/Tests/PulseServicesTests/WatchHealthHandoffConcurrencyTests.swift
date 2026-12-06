import Foundation
import PulseDomain
import PulseServices
import PulseWatchLink
import Testing

/// Un écrivain Santé dont on peut retenir la prochaine écriture : elle reste suspendue jusqu'à `release`, le temps qu'un compte
/// rendu de la montre arrive. Les autres appels passent à la doublure en mémoire.
actor GatedWorkoutHealthWriter: WorkoutHealthWriting {
    struct Failure: Error {}

    let inner: StubWorkoutHealthWriter
    private(set) var saveCount = 0
    private var holdsNextSave = false
    private var failsOnSave = false
    private var held: CheckedContinuation<Void, Never>?
    private var heldWaiters: [CheckedContinuation<Void, Never>] = []

    init(access: HealthWriteAccess = .authorized) {
        inner = StubWorkoutHealthWriter(access: access)
    }

    func holdNextSave() { holdsNextSave = true }
    func setFailsOnSave(_ fails: Bool) { failsOnSave = fails }

    /// Attend que l'écriture retenue soit suspendue.
    func waitUntilHeld() async {
        guard held == nil else { return }
        await withCheckedContinuation { heldWaiters.append($0) }
    }

    func release() {
        held?.resume()
        held = nil
    }

    func writeAccess() async -> HealthWriteAccess { await inner.writeAccess() }
    func requestWriteAccess() async -> HealthWriteAccess { await inner.requestWriteAccess() }

    func save(_ entry: StrengthWorkoutEntry) async throws -> UUID {
        saveCount += 1
        if holdsNextSave {
            holdsNextSave = false
            await withCheckedContinuation { continuation in
                held = continuation
                heldWaiters.forEach { $0.resume() }
                heldWaiters = []
            }
        }
        if failsOnSave { throw Failure() }
        return try await inner.save(entry)
    }

    func deleteWorkout(id: UUID) async throws { try await inner.deleteWorkout(id: id) }
    func workoutID(forSession sessionID: UUID) async throws -> UUID? { try await inner.workoutID(forSession: sessionID) }
    func heartRateSummary(workoutID: UUID) async -> WorkoutHeartRateSummary? { await inner.heartRateSummary(workoutID: workoutID) }
}

/// Une tâche qui dit quand elle a fini, sans qu'on l'attende.
private actor Flag {
    private(set) var isRaised = false
    func raise() { isRaised = true }
}

/// Un compte rendu de la montre qui arrive pendant que l'iPhone écrit lui-même l'entraînement (spec V2c §5.6, anti-objectif
/// « deux entraînements dans Santé ») : les écritures Santé d'une séance passent l'une après l'autre, et l'on revient toujours à
/// un seul entraînement relié.
@Suite(.timeLimit(.minutes(1)))
struct WatchHealthHandoffConcurrencyTests {
    private let fixture = ActiveSessionFixture()
    private let handoffs = InMemoryWatchHandoffStore()
    private let ended = TestClock.date("2026-11-02T08:55")

    private func exporter(_ writer: GatedWorkoutHealthWriter) -> HealthWorkoutExporter {
        HealthWorkoutExporter(writer: writer, workouts: fixture.workouts, profiles: fixture.profiles,
                              measurements: InMemoryBodyMeasurementRepository(), calendar: TestClock.calendar)
    }

    private func handoff(_ writer: GatedWorkoutHealthWriter) -> WatchHealthHandoff {
        let clock = fixture.clock
        return WatchHealthHandoff(exporter: exporter(writer), writer: writer, workouts: fixture.workouts, store: handoffs,
                                  now: { clock.now })
    }

    /// Le push démarré à 8 h, une série validée ; la montre a rejoint à `watchJoinedAt`, ou l'iPhone ne l'a jamais su.
    private func started(_ writer: GatedWorkoutHealthWriter, handoff: WatchHealthHandoff,
                         watchJoinedAt: String? = nil) async throws -> (ActiveSessionService, LiveSession) {
        try await fixture.seedHistory(LiveFixtures.rampingBench)
        let service = fixture.makeService(health: exporter(writer), handoff: handoff)
        let live = try await service.start(ActiveSessionFixture.pushLaunch)
        if let watchJoinedAt {
            _ = try await service.watchRequestedState(workout: .running(beganAt: TestClock.date(watchJoinedAt)))
        }
        let bench = live.exercises[0]
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        fixture.clock.set("2026-11-02T08:55")
        return (service, live)
    }

    /// Le compte rendu part pendant l'écriture retenue de l'iPhone. Sans file commune, il passerait tout de suite : on lui
    /// laisse le temps de finir (au plus 200 ms) avant de relâcher l'écriture. Avec la file, il attend, et l'issue ne dépend
    /// pas de ce délai.
    private func deliverDuringTheExport(_ report: WatchWorkoutReport, to handoff: WatchHealthHandoff,
                                        writer: GatedWorkoutHealthWriter,
                                        finish: @escaping @Sendable () async throws -> WorkoutSession) async throws {
        await writer.holdNextSave()
        let finishing = Task { try await finish() }
        await writer.waitUntilHeld()
        let done = Flag()
        let receiving = Task {
            _ = await handoff.receive(report)
            await done.raise()
        }
        for _ in 0..<100 {
            if await done.isRaised { break }
            try await Task.sleep(for: .milliseconds(2))
        }
        await writer.release()
        _ = try await finishing.value
        await receiving.value
    }

    private func storedHealthID(_ id: UUID) async throws -> String? {
        try await fixture.workouts.session(id: id)?.healthKitUUID
    }

    @Test func savedReportDuringTheIPhoneExportLeavesOneLinkedWorkout() async throws {
        let writer = GatedWorkoutHealthWriter()
        let handoff = handoff(writer)
        let (service, live) = try await started(writer, handoff: handoff)
        let watchWorkout = UUID()
        let report = WatchWorkoutReport(sessionID: live.id, outcome: .saved(workoutID: watchWorkout), averageHeartRate: nil,
                                        maxHeartRate: nil)
        let ended = ended
        try await deliverDuringTheExport(report, to: handoff, writer: writer) {
            try await service.finish(overallRPE: 8, note: nil, endedAt: ended)
        }
        // L'entraînement de la montre est relié ; celui que l'iPhone a écrit entre-temps est supprimé.
        #expect(try await storedHealthID(live.id) == watchWorkout.uuidString)
        #expect(await writer.saveCount == 1)
        #expect(await writer.inner.saved.isEmpty)
        #expect(await writer.inner.deleted.count == 1)
        #expect(handoffs.all().isEmpty)
    }

    @Test func discardedReportDuringTheIPhoneExportWritesOnce() async throws {
        let writer = GatedWorkoutHealthWriter()
        let handoff = handoff(writer)
        let (service, live) = try await started(writer, handoff: handoff, watchJoinedAt: "2026-11-02T08:06")
        let report = WatchWorkoutReport(sessionID: live.id, outcome: .discarded, averageHeartRate: nil, maxHeartRate: nil)
        let ended = ended
        try await deliverDuringTheExport(report, to: handoff, writer: writer) {
            try await service.finish(overallRPE: 8, note: nil, endedAt: ended)
        }
        #expect(await writer.saveCount == 1)
        let written = try #require(await writer.inner.saved.keys.first)
        #expect(try await storedHealthID(live.id) == written.uuidString)
        #expect(handoffs.all().isEmpty)
    }

    /// iPhone verrouillé à l'arrivée du compte rendu « jeté » : l'écriture ratée garde la passation, le rattrapage écrit.
    @Test func discardedReportKeepsTheHandoffWhenTheIPhoneWriteFails() async throws {
        let writer = GatedWorkoutHealthWriter()
        let handoff = handoff(writer)
        let (service, live) = try await started(writer, handoff: handoff, watchJoinedAt: "2026-11-02T08:00")
        _ = try await service.finish(overallRPE: 8, note: nil, endedAt: ended)
        #expect(handoffs.all().count == 1)
        await writer.setFailsOnSave(true)
        _ = await handoff.receive(WatchWorkoutReport(sessionID: live.id, outcome: .discarded, averageHeartRate: nil,
                                                     maxHeartRate: nil))
        #expect(try await storedHealthID(live.id) == nil)
        #expect(handoffs.all().map(\.sessionID) == [live.id])
        await writer.setFailsOnSave(false)
        fixture.clock.set("2026-11-02T10:00")
        await handoff.catchUp()
        let written = try #require(await writer.inner.saved.keys.first)
        #expect(try await storedHealthID(live.id) == written.uuidString)
        #expect(handoffs.all().isEmpty)
    }

    /// Sans accès en écriture, le rattrapage n'écrirait pas davantage : la passation est soldée.
    @Test func discardedReportWithoutWriteAccessDropsTheHandoff() async throws {
        let writer = GatedWorkoutHealthWriter(access: .denied)
        let handoff = handoff(writer)
        let (service, live) = try await started(writer, handoff: handoff, watchJoinedAt: "2026-11-02T08:00")
        _ = try await service.finish(overallRPE: 8, note: nil, endedAt: ended)
        _ = await handoff.receive(WatchWorkoutReport(sessionID: live.id, outcome: .discarded, averageHeartRate: nil,
                                                     maxHeartRate: nil))
        #expect(await writer.saveCount == 0)
        #expect(handoffs.all().isEmpty)
    }
}

/// L'exportateur relit la séance autour de son écriture, et ne relie qu'une séance restée telle qu'on l'a lue.
@Suite(.timeLimit(.minutes(1)))
struct HealthWorkoutExporterConcurrencyTests {
    private let workouts = InMemoryWorkoutRepository()
    private let start = TestClock.date("2026-11-02T08:00")

    private func exporter(_ writer: some WorkoutHealthWriting) -> HealthWorkoutExporter {
        HealthWorkoutExporter(writer: writer, workouts: workouts, profiles: InMemoryProfileRepository(),
                              measurements: InMemoryBodyMeasurementRepository(), calendar: TestClock.calendar)
    }

    private func completed() async throws -> WorkoutSession {
        let session = WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(3_600), kind: .strength, source: .pulse,
                                     status: .completed, title: "Push", durationMinutes: 60, createdAt: start, updatedAt: start)
        try await workouts.save(session)
        return session
    }

    @Test func exportBacksOffWhenAWorkoutWasLinkedDuringTheWrite() async throws {
        let writer = GatedWorkoutHealthWriter()
        let exporter = exporter(writer)
        let session = try await completed()
        await writer.holdNextSave()
        let exporting = Task { await exporter.export(session) }
        await writer.waitUntilHeld()
        let watchWorkout = UUID()
        #expect(await exporter.link(session, workoutID: watchWorkout)?.healthKitUUID == watchWorkout.uuidString)
        await writer.release()
        #expect(await exporting.value.healthKitUUID == watchWorkout.uuidString)
        #expect(try await workouts.session(id: session.id)?.healthKitUUID == watchWorkout.uuidString)
        #expect(await writer.inner.saved.isEmpty)
        #expect(await writer.inner.deleted.count == 1)
    }

    @Test func exportNeverResurrectsASessionDeletedDuringTheWrite() async throws {
        let writer = GatedWorkoutHealthWriter()
        let exporter = exporter(writer)
        let session = try await completed()
        await writer.holdNextSave()
        let exporting = Task { await exporter.export(session) }
        await writer.waitUntilHeld()
        try await workouts.delete(id: session.id)
        await writer.release()
        _ = await exporting.value
        #expect(try await workouts.session(id: session.id) == nil)
        #expect(await writer.inner.saved.isEmpty)
    }

    /// L'iPhone a écrit entre la lecture de la séance et le lien : le lien échoue, la passation le rejouera sur la séance relue.
    @Test func linkRefusesASessionChangedSinceItWasRead() async throws {
        let exporter = exporter(StubWorkoutHealthWriter())
        let read = try await completed()
        var written = read
        let iPhoneWorkout = UUID()
        written.healthKitUUID = iPhoneWorkout.uuidString
        try await workouts.save(written)
        let watchWorkout = UUID()
        #expect(await exporter.link(read, workoutID: watchWorkout) == nil)
        #expect(try await workouts.session(id: read.id)?.healthKitUUID == iPhoneWorkout.uuidString)
        #expect(await exporter.link(written, workoutID: watchWorkout)?.healthKitUUID == watchWorkout.uuidString)
        // Déjà relié à ce même entraînement : rien ne change, le lien réussit.
        #expect(await exporter.link(read, workoutID: watchWorkout)?.healthKitUUID == watchWorkout.uuidString)
    }
}
