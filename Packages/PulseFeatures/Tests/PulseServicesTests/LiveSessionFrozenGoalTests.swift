import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// L'objectif du jour est figé au lancement de la séance (Overload, `SPEC.md` §7.10) : il ne suit ni une série ajoutée, ni un
/// changement de type, ni le report d'une charge. Un premier passage sur l'exercice n'en a pas, quel que soit le genre de
/// charge. Le 🎯 en séance, le récap et l'historique lisent le même objectif.
struct LiveSessionFrozenGoalTests {
    private typealias Fix = LiveFixtures

    private func session(_ reference: ExerciseReference, history: [(Double?, Int)] = [], warmups: Bool = false) -> LiveSession {
        let sets = history.enumerated().map { index, done in Fix.done(reference, done.0, done.1, order: index) }
        return Fix.session(Fix.launch(Fix.day([Fix.exercise(reference)]), nil),
                           history: sets.isEmpty ? [:] : [reference: sets], warmups: warmups)
    }

    /// Saisit les valeurs données (aucune : la proposition), puis valide la série par le vrai chemin de la séance.
    private func validate(_ session: inout LiveSession, _ index: Int, weightKg: Double?? = nil, reps: Int?? = nil) {
        let exercise = session.exercises[0]
        let set = exercise.sets[index]
        if weightKg != nil || reps != nil {
            session.applyStructure(.edit(exercise: exercise.id, set: set.id, weightKg: weightKg, reps: reps), now: .t1)
        }
        session.applyStructure(.validate(exercise: exercise.id, set: set.id), now: .t1)
    }

    private func saved(_ session: LiveSession) -> WorkoutSession {
        session.workoutSession(status: .completed, endedAt: .t2, overallRPE: nil, note: nil, savedAt: .t2)
    }

    /// Le compte de l'historique et des stats, sur la séance telle qu'elle s'enregistre.
    private func tally(_ session: LiveSession) -> GoalTally {
        SessionGoals.tally(of: saved(session).sets, loadKind: Fix.directory.loadKind(of:))
    }

    private func marks(_ session: LiveSession) -> [Bool] {
        let exercise = session.exercises[0]
        return exercise.sets.map(exercise.reachesGoal)
    }

    // MARK: Premier passage

    @Test func aFirstPassageWithAnExternalLoadHasNoGoalOnAnySet() {
        // Première presse : 100 × 10, 100 × 10, 100 × 8. La série 1 sert de proposition aux suivantes, pas d'objectif.
        var live = session(Fix.pecDeck)
        validate(&live, 0, weightKg: 100, reps: 10)
        validate(&live, 1)
        validate(&live, 2, reps: 8)
        #expect(live.exercises[0].sets.map(\.weightKg) == [100, 100, 100])
        #expect(live.exercises[0].sets.map(\.reps) == [10, 10, 8])
        #expect(live.exercises[0].sets.allSatisfy { $0.goal == nil })
        #expect(marks(live) == [false, false, false])
        #expect(saved(live).sets.allSatisfy { $0.plannedWeightKg == nil && $0.plannedReps == nil })
        #expect(tally(live).isEmpty)
    }

    @Test func aFirstPassageAssistedHasNoGoal() {
        // Premières tractions assistées : 20 kg d'aide × 10. Pas « 0 kg d'aide × 8 » manqué.
        var live = session(Fix.assistedPullUp)
        #expect(live.exercises[0].loadKind == .assisted)
        validate(&live, 0, weightKg: 20, reps: 10)
        #expect(marks(live).allSatisfy { !$0 })
        #expect(tally(live).isEmpty)
    }

    @Test func aFirstPassageAtBodyweightHasNoGoal() {
        // Le bas de la fourchette proposé au premier passage n'est pas un objectif.
        var live = session(Fix.pullUp)
        #expect(live.exercises[0].loadKind == .bodyweight)
        validate(&live, 0)
        #expect(marks(live).allSatisfy { !$0 })
        #expect(tally(live).isEmpty)
    }

    // MARK: Objectif figé

    @Test func theGoalIsTheProposalAtLaunch() throws {
        var live = session(Fix.pecDeck, history: [(80, 10), (80, 10), (80, 10)])
        let sets = live.exercises[0].sets
        #expect(sets.allSatisfy { $0.goal != nil && $0.goal == $0.proposed })
        for index in sets.indices { validate(&live, index) }
        #expect(marks(live) == [true, true, true])
        #expect(tally(live) == GoalTally(reached: 1, total: 1))
        let first = try #require(saved(live).sets.first)
        #expect(first.plannedWeightKg == 80 && first.plannedReps == sets[0].proposed.reps)
    }

    @Test func anAddedSetHasNoGoal() throws {
        // 3 séries atteintes, puis une 4e en bonus à 80 × 6 : l'exercice reste atteint.
        var live = session(Fix.pecDeck, history: [(80, 10), (80, 10), (80, 10)])
        for index in 0..<3 { validate(&live, index) }
        live.applyStructure(.addSet(exercise: live.exercises[0].id), now: .t1)
        validate(&live, 3, reps: 6)
        #expect(live.exercises[0].sets[3].goal == nil)
        #expect(marks(live) == [true, true, true, false])
        #expect(tally(live) == GoalTally(reached: 1, total: 1))
        let bonus = try #require(saved(live).sets.last)
        #expect(bonus.plannedWeightKg == nil && bonus.plannedReps == nil)
    }

    @Test func anAddedSetDoesNotCountForTheMissRule() {
        // Les 6 reps de la série ajoutée sont sous le bas de la fourchette (8) : sans objectif, elles ne comptent pas comme
        // un échec. Deux séances pareilles ne baissent donc pas la charge.
        var live = session(Fix.pecDeck, history: [(80, 10), (80, 10), (80, 10)])
        for index in 0..<3 { validate(&live, index) }
        live.applyStructure(.addSet(exercise: live.exercises[0].id), now: .t1)
        validate(&live, 3, reps: 6)
        let sets = saved(live).sets
        #expect(LoadDropRule.drop(daysSinceLast: nil, recentSets: [sets, sets], exercise: Fix.exercise(Fix.pecDeck),
                                  tracksDuration: false) == nil)
    }

    @Test func aWarmupTurnedIntoAWorkingSetHasNoGoal() throws {
        var live = session(Fix.bench, history: [(60, 12), (70, 5), (70, 5)], warmups: true)
        let bench = live.exercises[0]
        let warmup = try #require(bench.sets.first)
        #expect(warmup.setType == .warmup && warmup.goal == nil)
        live.applyStructure(.setType(exercise: bench.id, set: warmup.id, .working), now: .t1)
        validate(&live, 0)
        let turned = live.exercises[0].sets[0]
        #expect(turned.setType == .working && turned.completedAt != nil)
        #expect(live.exercises[0].goal(of: turned) == nil)
        #expect(!live.exercises[0].reachesGoal(turned))
        #expect(saved(live).sets.first?.plannedReps == nil)
        #expect(tally(live).isEmpty)
    }

    @Test func aCarriedLoadKeepsTheGoalOfTheFollowingSets() {
        // 70 kg au lieu de 80 sur la série 1 : les suivantes passent à 70 kg, l'objectif reste 80 kg.
        var live = session(Fix.pecDeck, history: [(80, 10), (80, 10), (80, 10)])
        validate(&live, 0, weightKg: 70)
        validate(&live, 1)
        validate(&live, 2)
        #expect(live.exercises[0].sets.map(\.weightKg) == [70, 70, 70])
        #expect(live.exercises[0].sets.map(\.goal?.weightKg) == [80, 80, 80])
        #expect(marks(live) == [false, false, false])
        #expect(saved(live).sets.map(\.plannedWeightKg) == [80, 80, 80])
        #expect(tally(live) == GoalTally(reached: 0, total: 1))
    }

    // MARK: Remplacement

    @Test func aReplacementWithHistoryHasItsOwnGoalAndOneWithoutHasNone() throws {
        let dumbbellBench = ExerciseReference.content(id: "bench-press-dumbbell")
        let live = session(Fix.bench, history: [(60, 10), (60, 9), (60, 8)])
        func replacement(history: [WorkoutSet]) throws -> LiveExercise {
            try #require(ReplacementPlanner.replacement(
                of: live.exercises[0], with: dumbbellBench, reason: .machineBusy, directory: Fix.directory, history: history,
                settings: nil, profile: Fix.profile(), policy: live.policy))
        }
        let known = try replacement(history: [Fix.done(dumbbellBench, 24, 10), Fix.done(dumbbellBench, 24, 10, order: 1)])
        let working = known.sets.filter { $0.setType != .warmup }
        #expect(!working.isEmpty && working.allSatisfy { $0.goal != nil && $0.goal == $0.proposed })
        let estimated = try replacement(history: [])
        #expect(estimated.sets.allSatisfy { $0.goal == nil })
    }

    // MARK: Séance enregistrée

    @Test func theGoalSurvivesASnapshotAndAnOlderSnapshotStillDecodes() throws {
        let live = session(Fix.pecDeck, history: [(80, 10), (80, 10), (80, 10)])
        #expect(LiveSession.decode(try live.encoded()) == live)

        // Une séance en cours enregistrée avant l'objectif figé se relit, sans objectif.
        var json = try #require(try JSONSerialization.jsonObject(with: live.encoded()) as? [String: Any])
        var exercises = try #require(json["exercises"] as? [[String: Any]])
        var sets = try #require(exercises[0]["sets"] as? [[String: Any]])
        for index in sets.indices { sets[index]["goal"] = nil }
        exercises[0]["sets"] = sets
        json["exercises"] = exercises
        let old = try #require(LiveSession.decode(try JSONSerialization.data(withJSONObject: json)))
        #expect(old.exercises[0].sets.allSatisfy { $0.goal == nil })
        #expect(old.exercises[0].sets.map(\.proposed) == live.exercises[0].sets.map(\.proposed))
    }
}
