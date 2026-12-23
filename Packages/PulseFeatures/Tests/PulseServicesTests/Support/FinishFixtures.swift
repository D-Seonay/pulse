import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// Hand-written in-progress sessions for the recap, saving and abandoning: they start at 8:00, the clock's start time
/// in `ActiveSessionFixture`.
enum FinishFixtures {
    static let start = TestClock.date("2026-11-02T08:00")

    /// A set with the given values, validated at `time` if given; its proposal equals its values except `proposed`.
    /// Outside warm-ups, the proposal is also the goal frozen at launch (an exercise already done), except `hasGoal: false`.
    static func set(_ weightKg: Double?, _ reps: Int?, type: SetType = .working, at time: String? = nil, rpe: Double? = nil,
                    proposed: ProposedSet? = nil, hasGoal: Bool = true) -> LiveSet {
        let proposal = proposed ?? ProposedSet(weightKg: weightKg, reps: reps)
        return LiveSet(setType: type, proposed: proposal, weightKg: weightKg, reps: reps, rpe: rpe, isEdited: proposed != nil,
                       completedAt: time.map(TestClock.date), goal: type == .warmup || !hasGoal ? nil : proposal)
    }

    /// Warm-ups 20 × 10 (8:10), 60 × 12 (8:20) and 72.5 × 5 (8:40, proposed 70 × 5) validated, then 72.5 × 5 not validated.
    static func benchSets(rpes: (Double?, Double?) = (nil, nil)) -> [LiveSet] {
        [set(20, 10, type: .warmup, at: "2026-11-02T08:10"),
         set(60, 12, at: "2026-11-02T08:20", rpe: rpes.0),
         set(72.5, 5, at: "2026-11-02T08:40", rpe: rpes.1, proposed: ProposedSet(weightKg: 70, reps: 5)),
         set(72.5, 5)]
    }

    static func bench(_ sets: [LiveSet], note: String? = nil) -> LiveExercise {
        LiveExercise(exercise: LiveFixtures.bench, name: "Développé couché à la barre", loadKind: .external, tracksDuration: false,
                     isBarbell: true, incrementKg: 2.5, restSeconds: 90, note: note, sets: sets)
    }

    static func pecDeck(_ sets: [LiveSet], note: String? = nil) -> LiveExercise {
        LiveExercise(exercise: LiveFixtures.pecDeck, name: "Écarté à la machine", loadKind: .external, tracksDuration: false,
                     isBarbell: false, incrementKg: 2.5, restSeconds: 60, note: note, sets: sets)
    }

    static func pullUp(_ sets: [LiveSet]) -> LiveExercise {
        LiveExercise(exercise: LiveFixtures.pullUp, name: "Tractions", loadKind: .bodyweight, tracksDuration: false,
                     isBarbell: false, incrementKg: 2.5, restSeconds: 120, sets: sets)
    }

    static func session(_ exercises: [LiveExercise], lastActionAt: String = "2026-11-02T08:40",
                        applied: [SessionAdjustment] = [], refused: [SessionAdjustment] = []) -> LiveSession {
        LiveSession(title: "Push", startedAt: start, lastActionAt: TestClock.date(lastActionAt), appliedAdjustments: applied,
                    refusedAdjustments: refused, exercises: exercises)
    }
}

extension ActiveSessionFixture {
    /// Saves the session in the snapshot, as after a relaunch, and returns a new service.
    func resume(_ session: LiveSession) async throws -> ActiveSessionService {
        try await store.save(ActiveSessionSnapshot(id: session.id, startedAt: session.startedAt, updatedAt: session.lastActionAt,
                                                   payload: try session.encoded()))
        return makeService()
    }

    /// The profile of an onboarding finished on September 1: the acute / chronic ratio has enough history.
    func completeOnboarding() async throws {
        try await profiles.save(UserProfile(onboardingCompletedAt: TestClock.date("2026-09-01T08:00"), createdAt: .t0,
                                            updatedAt: .t0))
    }
}
