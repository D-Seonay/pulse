import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Remplacer un exercice en plein super set : le remplaçant reprend le rang de l'exercice remplacé dans le groupe. Les tours
/// déjà faits comptent, et la série suivante, le repos et la Live Activity restent d'accord.
struct ActiveSessionSupersetReplaceTests {
    private typealias Fix = LiveFixtures
    private let fixture = ActiveSessionFixture()
    private static let dumbbellBench = ExerciseReference.content(id: "bench-press-dumbbell")

    /// Bench (repos 120 s) et pec deck (75 s) en super set, trois séries chacun.
    private func startSuperset() async throws -> (ActiveSessionService, LiveSession) {
        let service = fixture.makeService()
        let day = Fix.day([Fix.exercise(Fix.bench, order: 0, rest: 120, superset: 1),
                           Fix.exercise(Fix.pecDeck, order: 1, rest: 75, superset: 1)])
        return (service, try await service.start(Fix.launch(day, nil)))
    }

    private func validate(_ service: ActiveSessionService, _ exercise: LiveExercise, _ set: Int) async throws -> LiveSession {
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(30))
        return try await service.apply(.validate(exercise: exercise.id, set: exercise.sets[set].id))
    }

    private func replace(_ service: ActiveSessionService, _ exercise: LiveExercise,
                         with reference: ExerciseReference = dumbbellBench) async throws -> LiveSession {
        let replacement = try #require(try await service.replacement(for: exercise.id, with: reference, reason: .machineBusy))
        return try await service.apply(.replaceExercise(exercise.id, with: replacement))
    }

    /// Vrai quand la Live Activity annonce cette série de l'exercice : « Pec deck · série 2 ».
    private func announced(_ exercise: LiveExercise, set number: Int) async -> Bool {
        await fixture.activity.states.last?.nextSet?.hasPrefix("\(exercise.name) · série \(number)") == true
    }

    /// Après A1 et B1, A est remplacé : A′ reprend au tour 2. Sa première série est la suivante partout, elle ne lance pas le
    /// repos tant que B2 reste à faire, et B2 le lance.
    @Test func theReplacementResumesAtTheRoundOfTheOriginal() async throws {
        let (service, session) = try await startSuperset()
        let (bench, pecDeck) = (session.exercises[0], session.exercises[1])
        _ = try await validate(service, bench, 0)
        _ = try await validate(service, pecDeck, 0)

        let replaced = try await replace(service, bench)
        #expect(replaced.exercises.map(\.exercise) == [Fix.bench, Self.dumbbellBench, Fix.pecDeck])
        let dumbbell = replaced.exercises[1]
        #expect(dumbbell.sets.count == 2)
        let next = try #require(replaced.nextSet(after: replaced.lastCheckedSet))
        #expect(next.exerciseIndex == 1 && next.setIndex == 0)
        let state = try #require(await fixture.activity.states.last)
        #expect(state.nextSet?.hasPrefix("\(dumbbell.name) · série 1") == true)

        // A′1 est la série du tour 2 : le repos attend B2.
        let afterDumbbell = try await validate(service, dumbbell, 0)
        #expect(afterDumbbell.rest == nil)
        #expect(await announced(pecDeck, set: 2))
        let afterPecDeck = try await validate(service, pecDeck, 1)
        #expect(afterPecDeck.rest == LiveRest(startedAt: fixture.clock.now, endsAt: fixture.clock.now.addingTimeInterval(75),
                                              exerciseID: pecDeck.id))
        #expect(await announced(dumbbell, set: 2))
    }

    /// Les séries restantes se font dans l'ordre des tours : A′1, B2, A′2, B3.
    @Test func theRemainingSetsAlternateFromTheCurrentRound() async throws {
        let (service, session) = try await startSuperset()
        let (bench, pecDeck) = (session.exercises[0], session.exercises[1])
        _ = try await validate(service, bench, 0)
        _ = try await validate(service, pecDeck, 0)
        var replaced = try await replace(service, bench)

        var order: [[Int]] = []
        while let next = replaced.nextSet {
            order.append([next.exerciseIndex, next.setIndex])
            replaced.exercises[next.exerciseIndex].sets[next.setIndex].completedAt = fixture.clock.now
        }
        #expect(order == [[1, 0], [2, 1], [1, 1], [2, 2]])
    }

    /// L'échauffement du remplaçant passe juste avant sa première série de travail, pas avant les tours déjà faits.
    @Test func theWarmupOfTheReplacementComesBeforeItsFirstWorkingSet() async throws {
        let (service, session) = try await startSuperset()
        let (bench, pecDeck) = (session.exercises[0], session.exercises[1])
        _ = try await validate(service, bench, 0)
        _ = try await validate(service, pecDeck, 0)
        let dumbbell = try await replace(service, bench).exercises[1]
        var warmed = try await service.apply(.setType(exercise: dumbbell.id, set: dumbbell.sets[0].id, .warmup))

        let next = try #require(warmed.nextSet(after: warmed.lastCheckedSet))
        #expect(next.exerciseIndex == 1 && next.setIndex == 0)
        var order: [[Int]] = []
        while let next = warmed.nextSet {
            order.append([next.exerciseIndex, next.setIndex])
            warmed.exercises[next.exerciseIndex].sets[next.setIndex].completedAt = fixture.clock.now
        }
        #expect(order == [[1, 0], [1, 1], [2, 1], [2, 2]])
    }

    /// Remplacé avant sa série du tour, A′ fait encore le tour en cours : B1 fait, A′1 lance le repos du tour 1.
    @Test func aReplacementWithoutValidatedSetKeepsTheCurrentRound() async throws {
        let (service, session) = try await startSuperset()
        let (bench, pecDeck) = (session.exercises[0], session.exercises[1])
        _ = try await validate(service, pecDeck, 0)

        let replaced = try await replace(service, bench)
        #expect(replaced.exercises.map(\.exercise) == [Self.dumbbellBench, Fix.pecDeck])
        let dumbbell = replaced.exercises[0]
        let rested = try await validate(service, dumbbell, 0)
        #expect(rested.rest?.exerciseID == dumbbell.id)
        #expect(await announced(dumbbell, set: 2))
    }

    /// Un second remplacement garde les tours des deux premiers : A1, B1, A′1, B2 faits, A″ reprend au tour 3.
    @Test func aSecondReplacementKeepsTheRoundsOfBoth() async throws {
        let (service, session) = try await startSuperset()
        let (bench, pecDeck) = (session.exercises[0], session.exercises[1])
        _ = try await validate(service, bench, 0)
        _ = try await validate(service, pecDeck, 0)
        let dumbbell = try await replace(service, bench).exercises[1]
        _ = try await validate(service, dumbbell, 0)
        _ = try await validate(service, pecDeck, 1)

        let again = try await replace(service, dumbbell, with: .content(id: "push-up"))
        #expect(again.exercises.count == 4)
        let pushUp = again.exercises[2]
        #expect(pushUp.sets.count(where: { $0.setType != .warmup }) == 1)
        let next = try #require(again.nextSet(after: again.lastCheckedSet))
        #expect(next.exerciseIndex == 2)
        // Sa série est celle du tour 3 : le repos attend B3, la dernière de la séance, qui n'en lance pas.
        let last = try #require(pushUp.sets.firstIndex { $0.setType != .warmup })
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(30))
        let done = try await service.apply(.validate(exercise: pushUp.id, set: pushUp.sets[last].id))
        #expect(done.rest == nil)
        #expect(done.nextSet(after: done.lastCheckedSet).map { [$0.exerciseIndex, $0.setIndex] } == [3, 2])
    }

    /// Un groupe de trois : après A1, B1, C1 et A2, remplacer B. B′ reprend au tour 2, entre A et C.
    @Test func aTriSetReplacementKeepsItsPlaceBetweenItsPartners() async throws {
        let service = fixture.makeService()
        let day = Fix.day([Fix.exercise(Fix.bench, order: 0, rest: 120, superset: 1),
                           Fix.exercise(Fix.pecDeck, order: 1, rest: 75, superset: 1),
                           Fix.exercise(Fix.pullUp, order: 2, rest: 90, superset: 1)])
        let session = try await service.start(Fix.launch(day, nil))
        let (bench, pecDeck, pullUp) = (session.exercises[0], session.exercises[1], session.exercises[2])
        for exercise in [bench, pecDeck, pullUp] { _ = try await validate(service, exercise, 0) }
        _ = try await validate(service, bench, 1)

        var replaced = try await replace(service, pecDeck, with: .content(id: "push-up"))
        #expect(replaced.exercises.map(\.exercise) == [Fix.bench, Fix.pecDeck, .content(id: "push-up"), Fix.pullUp])
        let pushUp = replaced.exercises[2]
        #expect(pushUp.roundOffset == 1)
        let next = try #require(replaced.nextSet(after: replaced.lastCheckedSet))
        #expect(next.exerciseIndex == 2 && next.setIndex == 0)
        // B′1 est du tour 2 : le repos attend C2.
        #expect(try await validate(service, pushUp, 0).rest == nil)
        #expect(try await validate(service, pullUp, 1).rest?.exerciseID == pullUp.id)
        replaced = try #require(try await fixture.stored())
        var order: [[Int]] = []
        while let next = replaced.nextSet {
            order.append([next.exerciseIndex, next.setIndex])
            replaced.exercises[next.exerciseIndex].sets[next.setIndex].completedAt = fixture.clock.now
        }
        #expect(order == [[0, 2], [2, 1], [3, 2]])
    }

    /// Le dernier exercice du groupe remplacé après A1, B1, A2 : B′ fait la série du tour 2, qui lance le repos du tour.
    @Test func replacingTheLastExerciseOfTheGroupClosesTheCurrentRound() async throws {
        let (service, session) = try await startSuperset()
        let (bench, pecDeck) = (session.exercises[0], session.exercises[1])
        _ = try await validate(service, bench, 0)
        _ = try await validate(service, pecDeck, 0)
        _ = try await validate(service, bench, 1)

        let replaced = try await replace(service, pecDeck, with: .content(id: "push-up"))
        let pushUp = try #require(replaced.exercises.last)
        #expect(replaced.exercises.count == 3 && pushUp.roundOffset == 1)
        let next = try #require(replaced.nextSet(after: replaced.lastCheckedSet))
        #expect(next.exerciseIndex == 2 && next.setIndex == 0)
        let rested = try await validate(service, pushUp, 0)
        #expect(rested.rest?.exerciseID == pushUp.id)
        #expect(await announced(bench, set: 3))
    }

    // MARK: Format enregistré

    /// Une séance enregistrée avant ce champ se relit sans lui, et le champ fait l'aller-retour.
    @Test func roundOffsetIsOptionalInTheStoredSession() async throws {
        let (service, session) = try await startSuperset()
        let (bench, pecDeck) = (session.exercises[0], session.exercises[1])
        _ = try await validate(service, bench, 0)
        _ = try await validate(service, pecDeck, 0)
        let replaced = try await replace(service, bench)
        #expect(replaced.exercises.map(\.roundOffset) == [nil, 1, nil])
        let data = try replaced.encoded()
        #expect(LiveSession.decode(data) == replaced)

        // Le même JSON sans le champ : c'est ce qu'une version d'avant a écrit.
        var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var exercises = try #require(json["exercises"] as? [[String: Any]])
        #expect(exercises[1]["roundOffset"] as? Int == 1)
        for index in exercises.indices { exercises[index]["roundOffset"] = nil }
        json["exercises"] = exercises
        let old = try #require(LiveSession.decode(try JSONSerialization.data(withJSONObject: json)))
        #expect(old.exercises.map(\.roundOffset) == [nil, nil, nil])
        #expect(old.exercises.map(\.id) == replaced.exercises.map(\.id))
    }

    /// Un décalage illisible (négatif, ou énorme dans un JSON abîmé) est borné : l'ordre des séries reste calculable et
    /// aucune série n'est perdue.
    @Test func anOutOfRangeRoundOffsetIsClamped() async throws {
        let (service, session) = try await startSuperset()
        let (bench, pecDeck) = (session.exercises[0], session.exercises[1])
        _ = try await validate(service, bench, 0)
        _ = try await validate(service, pecDeck, 0)
        var replaced = try await replace(service, bench)
        for offset in [Int.max, -5] {
            replaced.exercises[1].roundOffset = offset
            var walked = replaced
            var count = 0
            while let next = walked.nextSet {
                walked.exercises[next.exerciseIndex].sets[next.setIndex].completedAt = fixture.clock.now
                count += 1
            }
            #expect(count == 4)
        }
    }
}
