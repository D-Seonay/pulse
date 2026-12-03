import Foundation
import PulseDomain
import PulseServices
import PulseWatchLink
import Testing

/// Les commandes de la montre (spec V2c §5.1) : elles passent par la file du service, comme l'écran de séance et la Live
/// Activity. Une commande en retard ne change rien et rend l'état à jour ; le statut HealthKit de la montre est retenu.
struct ActiveSessionWatchCommandTests {
    private typealias Fix = LiveFixtures
    private let counting = CountingActiveSessionStore()
    private let fixture: ActiveSessionFixture
    private let began = TestClock.date("2026-11-02T08:01")

    init() {
        fixture = ActiveSessionFixture(store: counting)
    }

    private func validate(_ set: LiveSet, weightKg: Double?, reps: Int?, durationSeconds: Int? = nil) -> WatchCommand {
        .validate(setID: set.id, weightKg: weightKg, reps: reps, durationSeconds: durationSeconds)
    }

    @Test func watchValidatesTheNextSetWithItsValues() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let proposed = bench.sets[0].proposed
        fixture.clock.set("2026-11-02T08:02")
        let command = validate(bench.sets[0], weightKg: proposed.weightKg, reps: proposed.reps)
        let reply = try #require(try await service.applyFromWatch(command, workout: .none))
        let stored = try #require(try await fixture.stored())
        let set = stored.exercises[0].sets[0]
        #expect(set.completedAt == fixture.clock.now && set.weightKg == proposed.weightKg && set.reps == proposed.reps)
        // Les mêmes valeurs que la série : pas de modification.
        #expect(!set.isEdited)
        #expect(stored.rest?.startedAt == fixture.clock.now && stored.lastActionAt == fixture.clock.now)
        // La réponse est l'état après la commande : la série suivante, le repos lancé.
        #expect(reply.current?.setID == bench.sets[1].id && reply.doneSets == 1)
        #expect(reply.rest?.startedAt == fixture.clock.now && reply.rest?.endsAt == stored.rest?.endsAt)
        #expect(await fixture.activity.states.last?.doneSets == 1)
        #expect(await fixture.watch.states.last?.doneSets == 1)
    }

    @Test func editedValuesAreSavedThenValidatedOnce() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let writes = await counting.saves
        let published = await fixture.watch.states.count
        fixture.clock.set("2026-11-02T08:02")
        let reply = try #require(try await service.applyFromWatch(validate(bench.sets[0], weightKg: 62.5, reps: 10), workout: .none))
        // Une seule écriture et une seule publication pour la modification et la validation.
        #expect(await counting.saves == writes + 1)
        #expect(await fixture.watch.states.count == published + 1)
        let set = try #require(try await fixture.stored()).exercises[0].sets[0]
        #expect(set.isEdited && set.weightKg == 62.5 && set.reps == 10 && set.completedAt == fixture.clock.now)
        #expect(reply.doneSets == 1 && reply.current?.setID == bench.sets[1].id)
        #expect(reply.current?.lastWeightKg == 62.5 && reply.current?.lastReps == 10)
    }

    @Test func staleWatchValidationChecksNothing() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        let writes = await counting.saves
        let published = await fixture.watch.states.count
        let activities = await fixture.activity.states.count
        fixture.clock.set("2026-11-02T08:02")
        // La série déjà cochée sur l'iPhone, puis une série qui n'est pas la suivante.
        let again = try #require(try await service.applyFromWatch(validate(bench.sets[0], weightKg: 60, reps: 12), workout: .none))
        let later = session.exercises[1].sets[0]
        let skipped = try #require(try await service.applyFromWatch(validate(later, weightKg: 40, reps: 10), workout: .none))
        for reply in [again, skipped] {
            #expect(reply.current?.setID == bench.sets[1].id && reply.doneSets == 1)
        }
        #expect(try await fixture.stored()?.doneWorkingSets == 1)
        #expect(await counting.saves == writes)
        #expect(await fixture.watch.states.count == published)
        #expect(await fixture.activity.states.count == activities)
    }

    @Test func watchAndActivityValidatingTheSameSetCheckItOnce() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let proposed = bench.sets[0].proposed
        let command = validate(bench.sets[0], weightKg: proposed.weightKg, reps: proposed.reps)
        let writes = await counting.saves
        let published = await fixture.watch.states.count
        let activities = await fixture.activity.states.count
        let fromActivity = Task { try await service.validateFromActivity(set: bench.sets[0].id) }
        let fromWatch = Task { try await service.applyFromWatch(command, workout: .none) }
        let activityResult = try await fromActivity.value
        let reply = try #require(try await fromWatch.value)
        let stored = try #require(try await fixture.stored())
        // Sans la file, les deux coches liraient la même séance et écriraient chacune : une seule écriture, une seule
        // publication vers la montre et vers l'activité.
        #expect(await counting.saves == writes + 1)
        #expect(await fixture.watch.states.count == published + 1)
        #expect(await fixture.activity.states.count == activities + 1)
        #expect(stored.doneWorkingSets == 1)
        #expect(stored.exercises[0].sets[0].completedAt != nil && stored.exercises[0].sets[1].completedAt == nil)
        // Celle qui passe en second voit la série déjà cochée : l'activité ne rend rien, la montre l'état à jour.
        #expect(reply.current?.setID == bench.sets[1].id && reply.doneSets == 1)
        #expect(activityResult == nil || activityResult == stored)
    }

    @Test func outOfRangeValuesAreClamped() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        _ = try await service.applyFromWatch(validate(bench.sets[0], weightKg: -5, reps: 250), workout: .none)
        let set = try #require(try await fixture.stored()).exercises[0].sets[0]
        #expect(set.weightKg == 0 && set.reps == 100 && set.completedAt != nil)
        fixture.clock.set("2026-11-02T08:02")
        _ = try await service.applyFromWatch(validate(bench.sets[1], weightKg: 70, reps: 0), workout: .none)
        #expect(try await fixture.stored()?.exercises[0].sets[1].reps == 1)
    }

    @Test func outOfRangeDurationsAreClamped() async throws {
        let service = fixture.makeService()
        let session = try await service.start(Fix.launch(Fix.day([Fix.exercise(Fix.plank, order: 0, sets: 2)]), nil))
        let plank = session.exercises[0]
        // Gainage au poids du corps : sans charge, le lest vaut 0, la série se valide.
        _ = try await service.applyFromWatch(validate(plank.sets[0], weightKg: nil, reps: nil, durationSeconds: 2), workout: .none)
        fixture.clock.set("2026-11-02T08:02")
        _ = try await service.applyFromWatch(validate(plank.sets[1], weightKg: nil, reps: nil, durationSeconds: 1_000),
                                         workout: .none)
        let sets = try #require(try await fixture.stored()).exercises[0].sets
        #expect(sets.map(\.durationSeconds) == [5, 600])
        #expect(sets.allSatisfy { $0.completedAt != nil })
    }

    @Test func missingWeightForExternalLoadIsRefused() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let writes = await counting.saves
        fixture.clock.set("2026-11-02T08:02")
        let reply = try #require(try await service.applyFromWatch(validate(bench.sets[0], weightKg: nil, reps: 12), workout: .none))
        #expect(reply.current?.setID == bench.sets[0].id && reply.doneSets == 0)
        #expect(try await fixture.stored()?.doneWorkingSets == 0)
        #expect(await counting.saves == writes)
    }

    @Test func skipAimedAtAnOlderRestKeepsTheCurrentOne() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let first = fixture.clock.now
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        fixture.clock.set("2026-11-02T08:01")
        let second = fixture.clock.now
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[1].id))
        fixture.clock.set("2026-11-02T08:02")
        let stale = try #require(try await service.applyFromWatch(.skipRest(restStartedAt: first), workout: .none))
        #expect(stale.rest?.startedAt == second)
        #expect(try await fixture.stored()?.rest?.startedAt == second)
        let skipped = try #require(try await service.applyFromWatch(.skipRest(restStartedAt: second), workout: .none))
        #expect(skipped.rest == nil)
        #expect(try await fixture.stored()?.rest == nil)
    }

    @Test func restStepsAimedAtTheCurrentRestMoveIt() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let start = fixture.clock.now
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        fixture.clock.set(date: start.addingTimeInterval(10))
        let plus = try #require(try await service.applyFromWatch(.restPlus30(restStartedAt: start), workout: .none))
        #expect(plus.rest?.endsAt == start.addingTimeInterval(195))
        fixture.clock.set(date: start.addingTimeInterval(20))
        let minus = try #require(try await service.applyFromWatch(.restMinus30(restStartedAt: start), workout: .none))
        #expect(minus.rest?.endsAt == start.addingTimeInterval(165))
        #expect(try await fixture.stored()?.rest?.endsAt == start.addingTimeInterval(165))
    }

    /// Le repos commence à un instant quelconque (sous la milliseconde) ; la montre renvoie le `startedAt` qu'elle a décodé.
    @Test func restCommandsAimAtTheRestTheWatchDecoded() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let started = Date(timeIntervalSinceReferenceDate: 815_000_000.274_246_2)
        fixture.clock.set(date: started)
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        let published = try #require(try await service.watchState())
        let data = try WatchCodec.encode(.state(published))
        guard case let .message(.state(decoded?)) = WatchCodec.decode(data) else { Issue.record("état illisible"); return }
        let restStartedAt = try #require(decoded.rest?.startedAt)
        fixture.clock.set(date: started.addingTimeInterval(10))
        let plus = try #require(try await service.applyFromWatch(.restPlus30(restStartedAt: restStartedAt), workout: .none))
        #expect(plus.rest?.endsAt == started.addingTimeInterval(195))
        fixture.clock.set(date: started.addingTimeInterval(20))
        let skipped = try #require(try await service.applyFromWatch(.skipRest(restStartedAt: restStartedAt), workout: .none))
        #expect(skipped.rest == nil)
        #expect(try await fixture.stored()?.rest == nil)
    }

    /// Une date à la milliseconde près, comme si la montre l'avait arrondie, vise encore le repos.
    @Test func restCommandsTolerateAMillisecondRounding() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let started = Date(timeIntervalSinceReferenceDate: 815_000_000.274_246_2)
        fixture.clock.set(date: started)
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        let rounded = Date(timeIntervalSince1970: (started.timeIntervalSince1970 * 1_000).rounded() / 1_000)
        #expect(rounded != started)
        fixture.clock.set(date: started.addingTimeInterval(10))
        let skipped = try #require(try await service.applyFromWatch(.skipRest(restStartedAt: rounded), workout: .none))
        #expect(skipped.rest == nil)
        // Une milliseconde d'écart, c'est un autre repos.
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[1].id))
        let rest = try #require(try await fixture.stored()?.rest)
        let other = rest.startedAt.addingTimeInterval(0.001)
        let kept = try #require(try await service.applyFromWatch(.skipRest(restStartedAt: other), workout: .none))
        #expect(kept.rest?.startedAt == rest.startedAt)
    }

    @Test func plus30OnAFinishedRestDoesNothing() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        let start = fixture.clock.now
        _ = try await service.apply(.validate(exercise: bench.id, set: bench.sets[0].id))
        let writes = await counting.saves
        let published = await fixture.watch.states.count
        fixture.clock.set(date: start.addingTimeInterval(200))
        let reply = try #require(try await service.applyFromWatch(.restPlus30(restStartedAt: start), workout: .none))
        #expect(reply.rest == nil && reply.lastActionAt == start)
        #expect(await counting.saves == writes)
        #expect(await fixture.watch.states.count == published)
        #expect(try await fixture.stored()?.lastActionAt == start)
    }

    @Test func runningWorkoutIsRememberedInTheSnapshot() async throws {
        let (service, session) = try await fixture.startPush()
        let reply = try #require(try await service.watchRequestedState(workout: .running(beganAt: began)))
        #expect(reply.sessionID == session.id && reply.doneSets == 0)
        #expect(try await fixture.stored()?.watchWorkoutBeganAt == began)
        // Le premier début est gardé : une commande, même périmée, ne le réécrit pas.
        let later = TestClock.date("2026-11-02T08:30")
        _ = try await service.applyFromWatch(.skipRest(restStartedAt: later), workout: .running(beganAt: later))
        #expect(try await fixture.stored()?.watchWorkoutBeganAt == began)
        // Ce n'est pas un geste de séance.
        #expect(try await fixture.stored()?.lastActionAt == session.lastActionAt)
    }

    /// Une séance HealthKit reprise après un plantage pendant une séance précédente rapporte un début d'avant celle-ci : il ne
    /// dit pas que la montre mesure cette séance, et n'est pas retenu. Une minute de marge pour les horloges des deux appareils.
    @Test func workoutBeganBeforeTheSessionIsNotRemembered() async throws {
        let (service, session) = try await fixture.startPush()
        let earlier = session.startedAt.addingTimeInterval(-61)
        _ = try await service.watchRequestedState(workout: .running(beganAt: earlier))
        #expect(try await fixture.stored()?.watchWorkoutBeganAt == nil)
        let justBefore = session.startedAt.addingTimeInterval(-60)
        _ = try await service.applyFromWatch(.skipRest(restStartedAt: began), workout: .running(beganAt: justBefore))
        #expect(try await fixture.stored()?.watchWorkoutBeganAt == justBefore)
    }

    @Test func staleCommandStillRemembersTheWorkout() async throws {
        let (service, _) = try await fixture.startPush()
        _ = try await service.applyFromWatch(.skipRest(restStartedAt: began), workout: .running(beganAt: began))
        #expect(try await fixture.stored()?.watchWorkoutBeganAt == began)
    }

    @Test func workoutStatusNoneKeepsTheRememberedDate() async throws {
        let (service, session) = try await fixture.startPush()
        let bench = session.exercises[0]
        _ = try await service.watchRequestedState(workout: .running(beganAt: began))
        fixture.clock.set("2026-11-02T08:02")
        let proposed = bench.sets[0].proposed
        _ = try await service.applyFromWatch(validate(bench.sets[0], weightKg: proposed.weightKg, reps: proposed.reps), workout: .none)
        _ = try await service.watchRequestedState(workout: .none)
        let stored = try #require(try await fixture.stored())
        #expect(stored.watchWorkoutBeganAt == began && stored.doneWorkingSets == 1)
    }

    @Test func commandWithoutSessionReturnsNil() async throws {
        let service = fixture.makeService()
        #expect(try await service.applyFromWatch(.skipRest(restStartedAt: began), workout: .running(beganAt: began)) == nil)
        #expect(try await service.watchRequestedState(workout: .running(beganAt: began)) == nil)
        #expect(try await fixture.stored() == nil)
        // Une séance passée n'est pas en direct : la montre ne la voit pas.
        let interval = DateInterval(start: TestClock.date("2026-10-28T18:00"), end: TestClock.date("2026-10-28T19:05"))
        let launch = SessionLaunch.past(Fix.day([Fix.exercise(Fix.bench, order: 0, rpe: 8, rest: 120)]), programID: UUID(),
                                        interval: interval)
        let past = try await service.start(launch)
        let command = validate(past.exercises[0].sets[0], weightKg: 60, reps: 10)
        #expect(try await service.applyFromWatch(command, workout: .none) == nil)
        #expect(try await fixture.stored()?.doneWorkingSets == 0)
    }
}

/// Le snapshot en mémoire, qui compte ses écritures.
actor CountingActiveSessionStore: ActiveSessionStore {
    private let inner = InMemoryActiveSessionStore()
    private(set) var saves = 0

    func load() async throws -> ActiveSessionSnapshot? {
        try await inner.load()
    }

    func save(_ snapshot: ActiveSessionSnapshot) async throws {
        saves += 1
        try await inner.save(snapshot)
    }

    func clear() async throws {
        try await inner.clear()
    }
}
