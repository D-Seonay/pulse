import Foundation
import PulseDomain
@testable import PulseRecoveryEngine
import Testing

struct SetGoalTests {
    private let bench = ExerciseReference.content(id: "bench-press-barbell")
    private let squat = ExerciseReference.content(id: "back-squat-barbell")
    private let dips = ExerciseReference.content(id: "dips-assisted")

    private func set(_ exercise: ExerciseReference? = nil, type: SetType = .working, planned: (Double?, Int?),
                     done: (Double?, Int?)) -> WorkoutSet {
        WorkoutSet(order: 0, exercise: exercise ?? bench, exerciseName: "Exercice", setType: type,
                   plannedWeightKg: planned.0, plannedReps: planned.1, actualWeightKg: done.0, actualReps: done.1)
    }

    // MARK: Règle « atteint »

    @Test func externalLoadNeedsTheWeightAndTheReps() throws {
        let goal = try #require(SetGoal(setType: .working, weightKg: 80, reps: 10, durationSeconds: nil, loadKind: .external))
        #expect(goal.isReached(weightKg: 80, reps: 10, durationSeconds: nil, loadKind: .external))
        #expect(goal.isReached(weightKg: 82.5, reps: 10, durationSeconds: nil, loadKind: .external))
        #expect(goal.isReached(weightKg: 80, reps: 12, durationSeconds: nil, loadKind: .external))
        #expect(!goal.isReached(weightKg: 80, reps: 9, durationSeconds: nil, loadKind: .external))
        #expect(!goal.isReached(weightKg: 77.5, reps: 12, durationSeconds: nil, loadKind: .external))
        #expect(!goal.isReached(weightKg: nil, reps: 10, durationSeconds: nil, loadKind: .external))
    }

    @Test func assistedWithoutPlannedHelpHasNoGoal() {
        // Premier passage en assisté : Pulse propose le bas de la fourchette sans assistance. Ce n'est pas « 0 kg d'aide × 8 ».
        #expect(SetGoal(setType: .working, weightKg: nil, reps: 8, durationSeconds: nil, loadKind: .assisted) == nil)
        // Avec un historique, l'assistance proposée est toujours écrite, 0 compris (« sans assistance »).
        #expect(SetGoal(setType: .working, weightKg: 0, reps: 8, durationSeconds: nil, loadKind: .assisted) != nil)
    }

    @Test func externalLoadWithoutPlannedWeightHasNoGoal() {
        // Premier passage sur l'exercice : Pulse ne propose que la fourchette, sans charge. Ce n'est pas un objectif.
        #expect(SetGoal(setType: .working, weightKg: nil, reps: 8, durationSeconds: nil, loadKind: .external) == nil)
        #expect(SetGoal(setType: .working, weightKg: 0, reps: 8, durationSeconds: nil, loadKind: .external) == nil)
    }

    @Test func bodyweightCountsTheBallastAsAtLeast() throws {
        let bare = try #require(SetGoal(setType: .working, weightKg: nil, reps: 12, durationSeconds: nil, loadKind: .bodyweight))
        #expect(bare.isReached(weightKg: nil, reps: 12, durationSeconds: nil, loadKind: .bodyweight))
        #expect(bare.isReached(weightKg: 5, reps: 12, durationSeconds: nil, loadKind: .bodyweight))
        #expect(!bare.isReached(weightKg: nil, reps: 11, durationSeconds: nil, loadKind: .bodyweight))
        let weighted = try #require(SetGoal(setType: .working, weightKg: 10, reps: 8, durationSeconds: nil, loadKind: .bodyweight))
        #expect(weighted.isReached(weightKg: 10, reps: 8, durationSeconds: nil, loadKind: .bodyweight))
        #expect(!weighted.isReached(weightKg: 7.5, reps: 8, durationSeconds: nil, loadKind: .bodyweight))
        #expect(!weighted.isReached(weightKg: nil, reps: 10, durationSeconds: nil, loadKind: .bodyweight))
    }

    @Test func assistedCountsTheHelpAsAtMost() throws {
        let goal = try #require(SetGoal(setType: .working, weightKg: 20, reps: 8, durationSeconds: nil, loadKind: .assisted))
        #expect(goal.isReached(weightKg: 20, reps: 8, durationSeconds: nil, loadKind: .assisted))
        #expect(goal.isReached(weightKg: 15, reps: 8, durationSeconds: nil, loadKind: .assisted))
        #expect(goal.isReached(weightKg: nil, reps: 8, durationSeconds: nil, loadKind: .assisted))
        #expect(!goal.isReached(weightKg: 25, reps: 8, durationSeconds: nil, loadKind: .assisted))
        #expect(!goal.isReached(weightKg: 15, reps: 7, durationSeconds: nil, loadKind: .assisted))
    }

    @Test func heldExercisesCompareTheDuration() throws {
        let goal = try #require(SetGoal(setType: .working, weightKg: nil, reps: nil, durationSeconds: 45, loadKind: .bodyweight))
        #expect(goal.isReached(weightKg: nil, reps: nil, durationSeconds: 45, loadKind: .bodyweight))
        #expect(goal.isReached(weightKg: nil, reps: nil, durationSeconds: 60, loadKind: .bodyweight))
        #expect(!goal.isReached(weightKg: nil, reps: nil, durationSeconds: 40, loadKind: .bodyweight))
        #expect(!goal.isReached(weightKg: nil, reps: nil, durationSeconds: nil, loadKind: .bodyweight))
    }

    @Test func warmupsAndDropSetsHaveNoGoalButFailureSetsDo() {
        #expect(SetGoal(setType: .warmup, weightKg: 40, reps: 8, durationSeconds: nil, loadKind: .external) == nil)
        #expect(SetGoal(setType: .drop, weightKg: 60, reps: 10, durationSeconds: nil, loadKind: .external) == nil)
        #expect(SetGoal(setType: .failure, weightKg: 60, reps: 10, durationSeconds: nil, loadKind: .external) != nil)
    }

    @Test func aGoalNeedsRepsOrADuration() {
        #expect(SetGoal(setType: .working, weightKg: 60, reps: nil, durationSeconds: nil, loadKind: .external) == nil)
        #expect(SetGoal(setType: .working, weightKg: 60, reps: 0, durationSeconds: nil, loadKind: .external) == nil)
    }

    @Test func aSavedSetReadsItsPlannedValues() {
        #expect(SetGoal.outcome(of: set(planned: (80, 10), done: (80, 10)), loadKind: .external)?.isReached == true)
        #expect(SetGoal.outcome(of: set(planned: (80, 10), done: (80, 9)), loadKind: .external)?.isReached == false)
        #expect(SetGoal.outcome(of: set(planned: (nil, nil), done: (80, 9)), loadKind: .external) == nil)
        #expect(SetGoal.outcome(of: set(type: .warmup, planned: (40, 8), done: (40, 8)), loadKind: .external) == nil)
    }

    // MARK: Exercices atteints

    @Test func anExerciseCountsWhenEveryWorkingSetWithAGoalIsReached() {
        let sets = [
            set(bench, type: .warmup, planned: (40, 8), done: (40, 5)),
            set(bench, planned: (80, 10), done: (80, 10)),
            set(bench, planned: (80, 10), done: (80, 10)),
            set(bench, type: .drop, planned: (60, 10), done: (60, 6)),
            set(squat, planned: (100, 5), done: (100, 5)),
            set(squat, planned: (100, 5), done: (100, 4)),
            set(dips, planned: (nil, nil), done: (nil, 8))
        ]
        let tally = SessionGoals.tally(of: sets, loadKind: { _ in .external })
        #expect(tally == GoalTally(reached: 1, total: 2))
    }

    @Test func noGoalGivesAnEmptyTally() {
        let tally = SessionGoals.tally(of: [set(planned: (nil, 8), done: (60, 8))], loadKind: { _ in .external })
        #expect(tally == GoalTally(reached: 0, total: 0))
        #expect(tally.isEmpty)
    }

    @Test func talliesAddUp() {
        var total = GoalTally(reached: 1, total: 2)
        total += GoalTally(reached: 3, total: 3)
        #expect(total == GoalTally(reached: 4, total: 5))
        #expect(total.rate == 0.8)
        #expect(GoalTally().rate == nil)
    }
}
