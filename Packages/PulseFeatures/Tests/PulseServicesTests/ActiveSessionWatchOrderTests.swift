import Foundation
import PulseDomain
import PulseServices
import PulseWatchLink
import Testing

/// La montre suit les règles de la séance de l'iPhone : l'ordre des séries d'un super set qui commence par un échauffement, et
/// le refus d'enregistrer une séance sans série validée (issue #205).
struct ActiveSessionWatchOrderTests {
    private typealias Fix = LiveFixtures
    private let fixture = ActiveSessionFixture()
    private let ended = TestClock.date("2026-11-02T08:55")

    /// À chaque pas, la série que la montre affiche est celle que l'écran de séance marque « suivante », et la valider depuis
    /// la montre avance jusqu'à la dernière sans jamais rester sur une série.
    @Test func watchFollowsTheSupersetOrderWithAWarmUp() async throws {
        let service = fixture.makeService()
        let started = try await service.start(Fix.launch(Fix.day([Fix.exercise(Fix.bench, order: 0, rest: 120, superset: 1),
                                                                  Fix.exercise(Fix.pecDeck, order: 1, rest: 75, superset: 1)]), nil))
        let bench = started.exercises[0]
        var session = try await service.apply(.setType(exercise: bench.id, set: bench.sets[0].id, .warmup))
        let total = session.exercises.map(\.sets.count).reduce(0, +)
        var order: [UUID] = []
        while let next = session.nextSet(after: session.lastCheckedSet) {
            let expected = session.exercises[next.exerciseIndex].sets[next.setIndex]
            let current = try #require(try await service.watchState()?.current)
            #expect(current.setID == expected.id)
            #expect(current.exerciseName == session.exercises[next.exerciseIndex].name && current.number == next.setIndex + 1)
            let command = WatchCommand.validate(setID: current.setID, weightKg: current.weightKg ?? 40, reps: current.reps ?? 8,
                                                durationSeconds: current.durationSeconds)
            let state = try #require(try await service.applyFromWatch(command, workout: .none))
            order.append(current.setID)
            session = try #require(try await fixture.stored())
            #expect(session.exercises.flatMap(\.sets).first { $0.id == current.setID }?.completedAt != nil)
            // Le texte du repos nomme la même série que l'écran de la montre.
            if let rest = state.rest, let upcoming = state.current {
                #expect(rest.nextSet?.hasPrefix(upcoming.exerciseName) == true)
            }
            guard order.count <= total else { Issue.record("la montre tourne en rond"); return }
        }
        #expect(order.first == bench.sets[0].id)
        #expect(order.count == total && Set(order).count == total)
        #expect(try await service.watchState()?.current == nil)
    }

    /// « Terminer » sans série validée : rien n'est écrit, la montre garde la séance en cours (aucune fin ne lui part, elle ne
    /// jette ni n'écrit son entraînement), et l'abandon qui suit la referme sans rien enregistrer.
    @Test func finishWithoutAnyValidatedSetLeavesTheWatchRunningUntilAbandon() async throws {
        let (service, live) = try await fixture.startPush()
        _ = try await service.watchRequestedState(workout: .running(beganAt: live.startedAt))
        let before = await fixture.watch.calls
        await #expect(throws: ActiveSessionError.nothingValidated) {
            try await service.finish(overallRPE: 6, note: nil, endedAt: ended)
        }
        #expect(await fixture.watch.calls == before)
        let state = try #require(try await service.watchState())
        #expect(state.sessionID == live.id && state.ending == nil && state.current != nil)
        _ = try await service.abandon(endedAt: ended)
        guard case let .end(final) = try #require(await fixture.watch.calls.last) else { Issue.record("end attendu"); return }
        #expect(final?.ending == .abandoned)
        #expect(try await fixture.workouts.sessions(from: live.startedAt, to: .distantFuture).isEmpty)
        #expect(try await service.watchState() == nil)
    }
}
