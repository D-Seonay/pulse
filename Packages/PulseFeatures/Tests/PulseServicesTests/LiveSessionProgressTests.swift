import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

struct LiveSessionProgressTests {
    private typealias Fix = LiveFixtures

    private func supersetSession() -> LiveSession {
        let day = Fix.day([
            Fix.exercise(Fix.bench, order: 0, sets: 3, superset: 1),
            Fix.exercise(Fix.pecDeck, order: 1, sets: 3, superset: 1),
            Fix.exercise(Fix.plank, order: 2, sets: 2, reps: 30...60)
        ])
        return Fix.session(Fix.launch(day, nil))
    }

    private func validate(_ session: inout LiveSession, _ exercise: Int, _ set: Int) {
        session.exercises[exercise].sets[set].completedAt = .t1
    }

    @Test func supersetOrderAlternatesTheTwoExercises() throws {
        var session = supersetSession()
        let expected = [(0, 0), (1, 0), (0, 1), (1, 1), (0, 2), (1, 2), (2, 0), (2, 1)]
        for (exercise, set) in expected {
            let next = try #require(session.nextSet)
            #expect(next.exerciseIndex == exercise && next.setIndex == set)
            validate(&session, exercise, set)
        }
        #expect(session.nextSet == nil)
    }

    @Test func aTriSetRotatesThroughItsThreeExercisesRoundByRound() throws {
        let day = Fix.day([
            Fix.exercise(Fix.bench, order: 0, sets: 2, superset: 1),
            Fix.exercise(Fix.pecDeck, order: 1, sets: 3, superset: 1),
            Fix.exercise(Fix.pullUp, order: 2, sets: 2, superset: 1),
            Fix.exercise(Fix.plank, order: 3, sets: 1, reps: 30...60)
        ])
        var session = Fix.session(Fix.launch(day, nil))
        let expected = [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1), (1, 2), (3, 0)]
        for (exercise, set) in expected {
            let next = try #require(session.nextSet)
            #expect(next.exerciseIndex == exercise && next.setIndex == set)
            validate(&session, exercise, set)
        }
        #expect(session.nextSet == nil)
    }

    @Test func nextSetFollowsWhatIsStillToDoWhenSetsAreSkipped() throws {
        var session = supersetSession()
        validate(&session, 0, 0)
        validate(&session, 0, 1)
        let next = try #require(session.nextSet)
        #expect(next.exerciseIndex == 1 && next.setIndex == 0)
    }

    /// Spec M4 §15.2: the next set starts from the last validated one, not from the first one left unvalidated.
    @Test func theNextSetFollowsTheLastSetCheckedAndWrapsAround() throws {
        var session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench, order: 0), Fix.exercise(Fix.pecDeck, order: 1)]), nil))
        #expect(session.lastCheckedSet == nil)
        let first = try #require(session.nextSet(after: session.lastCheckedSet))
        #expect(first.exerciseIndex == 0 && first.setIndex == 0)
        // Bench 1 and 2 validated, bench 3 skipped, pec deck 1 validated: the next one is pec deck 2.
        session.exercises[0].sets[0].completedAt = TestClock.date("2026-11-02T08:05")
        session.exercises[0].sets[1].completedAt = TestClock.date("2026-11-02T08:10")
        session.exercises[1].sets[0].completedAt = TestClock.date("2026-11-02T08:15")
        let next = try #require(session.nextSet(after: session.lastCheckedSet))
        #expect(next.exerciseIndex == 1 && next.setIndex == 1)
        // With the pec deck done, we go back to the skipped bench 3.
        session.exercises[1].sets[1].completedAt = TestClock.date("2026-11-02T08:20")
        session.exercises[1].sets[2].completedAt = TestClock.date("2026-11-02T08:25")
        let wrapped = try #require(session.nextSet(after: session.lastCheckedSet))
        #expect(wrapped.exerciseIndex == 0 && wrapped.setIndex == 2)
    }

    @Test func theNextSetAfterASupersetSetIsItsPartner() throws {
        var session = supersetSession()
        validate(&session, 0, 0)
        let next = try #require(session.nextSet(after: session.lastCheckedSet))
        #expect(next.exerciseIndex == 1 && next.setIndex == 0)
    }

    @Test func aSessionWithoutExercisesHasNoNextSet() {
        let session = Fix.session(.free(policy: ProgressionPolicy(allowsIncrease: true)))
        #expect(session.nextSet == nil && session.plannedWorkingSets == 0 && session.doneWorkingSets == 0)
        #expect(session.tonnageKg == 0)
    }

    @Test func countsAndTonnageOnlyUseValidatedWorkingSets() {
        let day = Fix.day([Fix.exercise(Fix.bench, order: 0), Fix.exercise(Fix.pullUp, order: 1, sets: 2),
                          Fix.exercise(Fix.assistedPullUp, order: 2, sets: 1)])
        var session = Fix.session(Fix.launch(day, nil), history: [
            Fix.bench: [Fix.done(Fix.bench, 60, 10)], Fix.pullUp: [Fix.done(Fix.pullUp, 10, 8)],
            Fix.assistedPullUp: [Fix.done(Fix.assistedPullUp, 20, 8)]
        ])
        #expect(session.plannedWorkingSets == 6 && session.doneWorkingSets == 0 && session.tonnageKg == 0)
        // Bench 60 × 10 validated as proposed (reps 10 because 12 is not reached: 10 → 11 aimed).
        session.exercises[0].sets[0].completedAt = .t1
        session.exercises[0].sets[0].weightKg = 60
        session.exercises[0].sets[0].reps = 10
        // Weighted pull-ups 10 × 8, assisted: does not count in the tonnage.
        session.exercises[1].sets[0].completedAt = .t1
        session.exercises[1].sets[0].weightKg = 10
        session.exercises[1].sets[0].reps = 8
        session.exercises[2].sets[0].completedAt = .t1
        session.exercises[2].sets[0].weightKg = 20
        session.exercises[2].sets[0].reps = 8
        // Not validated: ignored.
        session.exercises[0].sets[1].weightKg = 100
        session.exercises[0].sets[1].reps = 10
        #expect(session.doneWorkingSets == 3)
        #expect(session.tonnageKg == 600 + 80)
    }

    @Test func warmUpSetsAreNotWorkingSets() {
        var session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench, sets: 2)]), nil))
        session.exercises[0].sets[0].setType = .warmup
        session.exercises[0].sets[0].completedAt = .t1
        session.exercises[0].sets[0].weightKg = 40
        session.exercises[0].sets[0].reps = 10
        #expect(session.plannedWorkingSets == 1 && session.doneWorkingSets == 0 && session.tonnageKg == 0)
        // The validated warmup set is no longer to do.
        #expect(session.nextSet?.setIndex == 1)
    }
}
