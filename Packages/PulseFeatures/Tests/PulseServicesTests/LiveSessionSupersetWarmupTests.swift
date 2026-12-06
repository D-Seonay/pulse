import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Un super set dont un exercice a des échauffements (issue #203) : les échauffements passent avant le premier tour, et les
/// tours s'apparient sur le rang parmi les séries de travail, pas sur le rang brut de la série.
struct LiveSessionSupersetWarmupTests {
    private typealias Fix = LiveFixtures
    private let fixture = ActiveSessionFixture()

    /// Un exercice du super set : ses séries, dont `warmups` d'échauffement en tête, et son repos.
    private struct Entry {
        var reference: ExerciseReference
        var sets: Int
        var warmups = 0
        var rest = 90
    }

    private func routine(_ entries: [Entry]) -> [RoutineExercise] {
        entries.enumerated().map { index, entry in
            Fix.exercise(entry.reference, order: index, sets: entry.sets, rest: entry.rest, superset: 1)
        }
    }

    private func session(_ entries: [Entry]) -> LiveSession {
        var session = Fix.session(Fix.launch(Fix.day(routine(entries)), nil))
        for (index, entry) in entries.enumerated() {
            for set in 0..<entry.warmups { session.exercises[index].sets[set].setType = .warmup }
        }
        return session
    }

    /// Valide les séries dans l'ordre que `nextSet` donne, et rend cet ordre.
    private func walk(_ session: LiveSession) -> [[Int]] {
        var session = session
        var order: [[Int]] = []
        while let next = session.nextSet {
            order.append([next.exerciseIndex, next.setIndex])
            session.exercises[next.exerciseIndex].sets[next.setIndex].completedAt = .t1
        }
        return order
    }

    // MARK: Ordre

    @Test func warmupsComeBeforeTheFirstRoundOfASuperset() {
        // Développé couché : 2 échauffements + 3 séries ; pec deck : 3 séries.
        let order = walk(session([Entry(reference: Fix.bench, sets: 5, warmups: 2), Entry(reference: Fix.pecDeck, sets: 3)]))
        #expect(order == [[0, 0], [0, 1], [0, 2], [1, 0], [0, 3], [1, 1], [0, 4], [1, 2]])
    }

    @Test func aTriSetPairsItsRoundsOnTheWorkingSets() {
        // 1 échauffement + 2 séries, 2 séries, 2 échauffements + 2 séries.
        let order = walk(session([Entry(reference: Fix.bench, sets: 3, warmups: 1), Entry(reference: Fix.pecDeck, sets: 2),
                                  Entry(reference: Fix.pullUp, sets: 4, warmups: 2)]))
        #expect(order == [[0, 0], [2, 0], [2, 1], [0, 1], [1, 0], [2, 2], [0, 2], [1, 1], [2, 3]])
    }

    @Test func theSetAfterAWarmupIsTheNextWarmupNotThePartner() throws {
        var session = session([Entry(reference: Fix.bench, sets: 5, warmups: 2), Entry(reference: Fix.pecDeck, sets: 3)])
        session.exercises[0].sets[0].completedAt = .t1
        let next = try #require(session.nextSet(after: session.lastCheckedSet))
        #expect(next.exerciseIndex == 0 && next.setIndex == 1)
        // Le dernier échauffement fait, le premier tour commence par la première série de travail du même exercice.
        session.exercises[0].sets[1].completedAt = TestClock.date("2026-11-02T08:05")
        let first = try #require(session.nextSet(after: session.lastCheckedSet))
        #expect(first.exerciseIndex == 0 && first.setIndex == 2)
        session.exercises[0].sets[2].completedAt = TestClock.date("2026-11-02T08:10")
        let partner = try #require(session.nextSet(after: session.lastCheckedSet))
        #expect(partner.exerciseIndex == 1 && partner.setIndex == 0)
    }

    @Test func anExerciseAloneKeepsItsSetsInTheirOrder() {
        // Hors super set, une série d'échauffement placée après une série de travail reste à sa place.
        var session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench, sets: 3)]), nil))
        session.exercises[0].sets[1].setType = .warmup
        #expect(walk(session) == [[0, 0], [0, 1], [0, 2]])
    }

    // MARK: Repos, notification, Live Activity

    private func start(_ entries: [Entry]) async throws -> (ActiveSessionService, LiveSession) {
        let service = fixture.makeService()
        var session = try await service.start(Fix.launch(Fix.day(routine(entries)), nil))
        for (index, entry) in entries.enumerated() {
            for set in 0..<entry.warmups {
                let exercise = session.exercises[index]
                session = try await service.apply(.setType(exercise: exercise.id, set: exercise.sets[set].id, .warmup))
            }
        }
        return (service, session)
    }

    private func validate(_ service: ActiveSessionService, _ exercise: LiveExercise, _ set: Int) async throws -> LiveSession {
        try await service.apply(.validate(exercise: exercise.id, set: exercise.sets[set].id))
    }

    private func rest(_ seconds: TimeInterval, of exercise: LiveExercise) -> LiveRest {
        LiveRest(startedAt: fixture.clock.now, endsAt: fixture.clock.now.addingTimeInterval(seconds), exerciseID: exercise.id)
    }

    /// Les exercices sont au poids du corps : sans charge à saisir, « Valider » de la Live Activity peut cocher la série.
    @Test func aSupersetWithWarmupsRestsAndNamesTheRightNextSet() async throws {
        let (service, session) = try await start([Entry(reference: Fix.pullUp, sets: 5, warmups: 2, rest: 120),
                                                  Entry(reference: Fix.assistedPullUp, sets: 3, rest: 75)])
        let (pullUp, assisted) = (session.exercises[0], session.exercises[1])
        // Premier échauffement : 60 s de repos, et la suite est le deuxième échauffement du même exercice.
        #expect(try await validate(service, pullUp, 0).rest == rest(60, of: pullUp))
        #expect(await fixture.notifier.scheduled.last?.message.body == "\(pullUp.name), série 2 : 8 rép.")
        #expect(await fixture.activity.states.last?.nextSet == "\(pullUp.name) · série 2 · 8 rép.")
        #expect(await fixture.activity.states.last?.nextSetID == pullUp.sets[1].id)
        // Deuxième échauffement : la suite est la première série de travail des tractions.
        #expect(try await validate(service, pullUp, 1).rest == rest(60, of: pullUp))
        #expect(await fixture.notifier.scheduled.last?.message.body == "\(pullUp.name), série 3 : 8 rép.")
        #expect(await fixture.activity.states.last?.nextSetID == pullUp.sets[2].id)
        // Premier tour : pas de repos tant que l'autre exercice n'a pas fait sa série du tour.
        #expect(try await validate(service, pullUp, 2).rest == nil)
        #expect(await fixture.activity.states.last?.nextSet?.hasPrefix("\(assisted.name) · série 1") == true)
        #expect(await fixture.activity.states.last?.nextSetID == assisted.sets[0].id)
        #expect(try await validate(service, assisted, 0).rest == rest(75, of: assisted))
        #expect(await fixture.notifier.scheduled.last?.message.body == "\(pullUp.name), série 4 : 8 rép.")
        #expect(await fixture.activity.states.last?.nextSetID == pullUp.sets[3].id)
        // Deuxième tour : même appariement, une série de travail de chaque côté.
        #expect(try await validate(service, pullUp, 3).rest == nil)
        #expect(try await validate(service, assisted, 1).rest == rest(75, of: assisted))
        #expect(await fixture.activity.states.last?.nextSet == "\(pullUp.name) · série 5 · 8 rép.")
    }

    @Test func aTriSetWithWarmupsRestsAfterTheThirdWorkingSetOfTheRound() async throws {
        let (service, session) = try await start([Entry(reference: Fix.assistedPullUp, sets: 3, warmups: 1, rest: 120),
                                                  Entry(reference: Fix.pecDeck, sets: 2, rest: 75),
                                                  Entry(reference: Fix.pullUp, sets: 4, warmups: 2, rest: 90)])
        let (assisted, pecDeck, pullUp) = (session.exercises[0], session.exercises[1], session.exercises[2])
        // Les échauffements des deux exercices passent d'abord, chacun avec ses 60 s.
        #expect(try await validate(service, assisted, 0).rest == rest(60, of: assisted))
        #expect(await fixture.activity.states.last?.nextSetID == pullUp.sets[0].id)
        #expect(try await validate(service, pullUp, 0).rest == rest(60, of: pullUp))
        #expect(try await validate(service, pullUp, 1).rest == rest(60, of: pullUp))
        #expect(await fixture.activity.states.last?.nextSetID == assisted.sets[1].id)
        // Le tour : le repos ne part qu'après la série de travail du troisième exercice.
        #expect(try await validate(service, assisted, 1).rest == nil)
        #expect(try await validate(service, pecDeck, 0).rest == nil)
        #expect(await fixture.activity.states.last?.nextSetID == pullUp.sets[2].id)
        #expect(try await validate(service, pullUp, 2).rest == rest(90, of: pullUp))
        #expect(await fixture.notifier.scheduled.last?.message.body.hasPrefix("\(assisted.name), série 3") == true)
    }
}
