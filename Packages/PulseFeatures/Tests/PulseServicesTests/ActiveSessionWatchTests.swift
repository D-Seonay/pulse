import Foundation
import PulseDomain
import PulseServices
import PulseWatchLink
import Testing

struct ActiveSessionWatchTests {
    private typealias Fix = FinishFixtures
    private let fixture = ActiveSessionFixture()
    private let ended = TestClock.date("2026-11-02T08:55")

    private func validate(_ service: ActiveSessionService, _ exercise: LiveExercise, _ set: Int) async throws -> LiveSession {
        try await service.apply(.validate(exercise: exercise.id, set: exercise.sets[set].id))
    }

    @Test func startPublishesToTheWatch() async throws {
        let (_, session) = try await fixture.startPush()
        let calls = await fixture.watch.calls
        #expect(calls.count == 1)
        guard case let .start(state) = calls[0] else { Issue.record("start attendu"); return }
        let bench = session.exercises[0]
        #expect(state.sessionID == session.id && state.title == session.title && state.startedAt == session.startedAt)
        #expect(state.lastActionAt == session.lastActionAt && state.revision == fixture.clock.now)
        #expect(state.doneSets == 0 && state.plannedSets == session.plannedWorkingSets)
        #expect(state.rest == nil && state.ending == nil && state.weightUnit == .kg)
        let current = try #require(state.current)
        #expect(current.setID == bench.sets[0].id && current.exerciseName == bench.name)
        #expect(current.number == 1 && current.count == bench.sets.count && current.kind == .working && current.load == .external)
        #expect(current.tracksDuration == false && current.isEdited == false && current.incrementKg == bench.incrementKg)
        #expect(current.weightKg == bench.sets[0].proposed.weightKg && current.reps == bench.sets[0].proposed.reps)
        #expect(current.lastWeightKg == nil && current.lastReps == nil && current.lastDurationSeconds == nil)
    }

    @Test func pastEntryNeverReachesTheWatch() async throws {
        let interval = DateInterval(start: TestClock.date("2026-10-28T18:00"), end: TestClock.date("2026-10-28T19:05"))
        let launch = SessionLaunch.past(LiveFixtures.day([LiveFixtures.exercise(LiveFixtures.bench, order: 0, rpe: 8, rest: 120)]),
                                        programID: UUID(), interval: interval)
        let service = fixture.makeService()
        let session = try await service.start(launch)
        _ = try await validate(service, session.exercises[0], 0)
        #expect(try await service.watchState() == nil)
        _ = try await service.finish(overallRPE: 7, note: nil, endedAt: interval.end)
        #expect(await fixture.watch.calls.isEmpty)
    }

    @Test func eachValidationPublishesANewerRevision() async throws {
        let (service, session) = try await fixture.startPush()
        let first = fixture.clock.now
        fixture.clock.set("2026-11-02T08:02")
        _ = try await validate(service, session.exercises[0], 0)
        fixture.clock.set("2026-11-02T08:04")
        _ = try await validate(service, session.exercises[0], 1)
        let states = await fixture.watch.states
        #expect(states.count == 3)
        #expect(states.map(\.revision) == [first, TestClock.date("2026-11-02T08:02"), TestClock.date("2026-11-02T08:04")])
        #expect(states.map(\.doneSets) == [0, 1, 2])
        // À la même heure, un geste sans effet ne publie rien : seule `lastActionAt` aurait pu changer, et elle n'a pas bougé.
        // Plus tard, le même geste publierait sa nouvelle `lastActionAt`.
        _ = try await service.apply(.skipRest)
        _ = try await service.apply(.skipRest)
        #expect(await fixture.watch.states.count == 4)
    }

    @Test func revisionsStrictlyIncreaseEvenIfTheClockGoesBack() async throws {
        let (service, session) = try await fixture.startPush()
        // Une validation au même instant que le départ, puis l'horloge qui recule d'une minute.
        _ = try await validate(service, session.exercises[0], 0)
        fixture.clock.set("2026-11-02T07:59")
        _ = try await validate(service, session.exercises[0], 1)
        let reply = try #require(try await service.watchState())
        let revisions = await fixture.watch.states.map(\.revision) + [reply.revision]
        #expect(revisions.count == 4)
        #expect(zip(revisions, revisions.dropFirst()).allSatisfy { $0 < $1 })
        // L'horloge rattrapée, la révision redevient l'heure de publication.
        fixture.clock.set("2026-11-02T08:05")
        #expect(try await service.watchState()?.revision == fixture.clock.now)
    }

    @Test func watchStateCarriesTheAppWeightUnit() async throws {
        let (service, _) = try await fixture.startPush()
        let state = try await PulseUnits.$scoped.withValue(PulseUnits(weightUnit: .lb)) { try await service.watchState() }
        #expect(state?.weightUnit == .lb)
        #expect(try await service.watchState()?.weightUnit == .kg)
    }

    @Test func watchStateCarriesTheNextSetAndItsLastValues() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        let state = try #require(try await service.watchState())
        let current = try #require(state.current)
        #expect(current.setID == bench.sets[1].id && current.number == 2)
        #expect(current.lastWeightKg == bench.sets[0].proposed.weightKg && current.lastReps == bench.sets[0].proposed.reps)
        let rest = try #require(state.rest)
        #expect(rest.startedAt == fixture.clock.now && rest.endsAt == fixture.clock.now.addingTimeInterval(165))
        #expect(rest.nextSet?.hasPrefix(bench.name) == true)
        #expect(state.doneSets == 1)
        // Une série modifiée porte ses valeurs, et l'indique.
        let edited = try await service.apply(.edit(exercise: bench.id, set: bench.sets[1].id, weightKg: .some(72.5)))
        #expect(edited.exercises[0].sets[1].isEdited)
        let changedState = try #require(try await service.watchState())
        let changed = try #require(changedState.current)
        #expect(changed.weightKg == 72.5 && changed.isEdited)
    }

    @Test func restControlsPublishTheNewRest() async throws {
        let (service, session) = try await fixture.startPush()
        _ = try await validate(service, session.exercises[0], 0)
        let start = fixture.clock.now
        fixture.clock.set(date: start.addingTimeInterval(10))
        _ = try await service.apply(.restPlus30)
        fixture.clock.set(date: start.addingTimeInterval(20))
        _ = try await service.apply(.restMinus30)
        let rests = await fixture.watch.states.compactMap(\.rest?.endsAt)
        #expect(rests == [165, 195, 165].map { start.addingTimeInterval($0) })
        fixture.clock.set(date: start.addingTimeInterval(30))
        _ = try await service.apply(.skipRest)
        #expect(await fixture.watch.states.last?.rest == nil)
    }

    @Test func finishSendsOnlyTheFinishedEnding() async throws {
        let service = try await fixture.resume(Fix.session([Fix.bench(Fix.benchSets())]))
        _ = try await service.finish(overallRPE: 8, note: nil, endedAt: ended)
        // L'état final est le seul envoi : aucun « aucune séance » ne le suit (il l'écraserait dans le contexte d'application).
        let calls = await fixture.watch.calls
        #expect(calls.count == 1)
        guard case let .end(final) = calls[0] else { Issue.record("end attendu"); return }
        #expect(final?.ending == .finished(endedAt: ended))
        // Une demande d'état après coup ne trouve plus de séance.
        #expect(try await service.watchState() == nil)
    }

    /// Un snapshot qui ne se lit pas (iPhone pas encore déverrouillé) n'est pas « aucune séance » : la montre jetterait sa
    /// séance HealthKit. Les trois lectures de la montre lèvent ; la séance revient avec la lecture.
    @Test func unreadableStoreThrowsInsteadOfNoSession() async throws {
        let store = FailingActiveSessionStore()
        let fixture = ActiveSessionFixture(store: store)
        let (service, session) = try await fixture.startPush()
        await store.setFailsOnLoad(true)
        await #expect(throws: FailingActiveSessionStore.Failure.self) { try await service.watchState() }
        await #expect(throws: FailingActiveSessionStore.Failure.self) {
            try await service.watchRequestedState(workout: .running(beganAt: session.startedAt))
        }
        await #expect(throws: FailingActiveSessionStore.Failure.self) {
            try await service.applyFromWatch(.skipRest(restStartedAt: session.startedAt), workout: .none)
        }
        await store.setFailsOnLoad(false)
        #expect(try await service.watchState()?.sessionID == session.id)
    }

    @Test func abandonSendsTheAbandonedEnding() async throws {
        let service = try await fixture.resume(Fix.session([Fix.bench(Fix.benchSets())]))
        _ = try await service.abandon(endedAt: ended)
        guard case let .end(final) = try #require(await fixture.watch.calls.last) else { Issue.record("end attendu"); return }
        #expect(final?.ending == .abandoned)
    }

    @Test func unreadableSnapshotEndsTheWatchToo() async throws {
        let snapshot = ActiveSessionSnapshot(startedAt: Fix.start, updatedAt: Fix.start, payload: Data("{\"formatVersion\":99}".utf8))
        try await fixture.store.save(snapshot)
        _ = try await fixture.makeService().abandon(endedAt: ended)
        #expect(await fixture.watch.calls == [.end(nil)])
        try await fixture.store.save(snapshot)
        _ = try await fixture.makeService().start(ActiveSessionFixture.pushLaunch)
        let calls = await fixture.watch.calls
        #expect(calls.count == 3 && calls[1] == .end(nil))
        await fixture.makeService().discardAfterErase()
        #expect(await fixture.watch.calls.last == .end(nil))
    }

    @Test func watchStateHasNoHealthValue() async throws {
        let (service, _) = try await fixture.startPush()
        let state = try #require(try await service.watchState())
        var labels: [String] = []
        func walk(_ value: Any) {
            for child in Mirror(reflecting: value).children {
                labels.append((child.label ?? "").lowercased())
                walk(child.value)
            }
        }
        walk(state)
        #expect(!labels.isEmpty)
        for forbidden in ["heart", "bpm", "energy", "calorie", "health", "pulse"] {
            #expect(!labels.contains { $0.contains(forbidden) }, "champ « \(forbidden) » interdit")
        }
    }
}
