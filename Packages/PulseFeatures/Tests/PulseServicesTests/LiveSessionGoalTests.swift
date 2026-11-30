import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

/// Le 🎯 d'une série en séance : l'objectif figé au lancement de la séance (`LiveSessionFrozenGoalTests` le suit en séance).
struct LiveSessionGoalTests {
    private typealias Fix = FinishFixtures

    @Test func aValidatedSetThatMatchesItsProposalReachesItsGoal() {
        let exercise = Fix.bench([
            Fix.set(70, 5, at: "2026-11-02T08:20"),
            Fix.set(70, 4, at: "2026-11-02T08:25", proposed: ProposedSet(weightKg: 70, reps: 5)),
            Fix.set(72.5, 5, at: "2026-11-02T08:30", proposed: ProposedSet(weightKg: 70, reps: 5)),
            Fix.set(70, 5)
        ])
        #expect(exercise.sets.map(exercise.reachesGoal) == [true, false, true, false])
    }

    @Test func warmupsDropSetsAndFirstPassagesShowNothing() {
        let exercise = Fix.bench([
            Fix.set(40, 8, type: .warmup, at: "2026-11-02T08:10"),
            Fix.set(60, 10, type: .drop, at: "2026-11-02T08:15"),
            Fix.set(60, 8, at: "2026-11-02T08:20", proposed: ProposedSet(weightKg: nil, reps: 8), hasGoal: false)
        ])
        #expect(exercise.sets.map(exercise.reachesGoal) == [false, false, false])
    }

    @Test func heldExercisesCompareTheProposedDuration() {
        var plank = LiveExercise(exercise: .content(id: "plank"), name: "Gainage", loadKind: .bodyweight, tracksDuration: true,
                                 isBarbell: false, incrementKg: 2.5, restSeconds: 60, sets: [])
        plank.sets = [
            LiveSet(proposed: ProposedSet(durationSeconds: 45), durationSeconds: 50, isEdited: true,
                    completedAt: TestClock.date("2026-11-02T08:20"), goal: ProposedSet(durationSeconds: 45)),
            LiveSet(proposed: ProposedSet(durationSeconds: 45), durationSeconds: 30, isEdited: true,
                    completedAt: TestClock.date("2026-11-02T08:22"), goal: ProposedSet(durationSeconds: 45))
        ]
        #expect(plank.sets.map(plank.reachesGoal) == [true, false])
    }
}
