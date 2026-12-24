import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The load drop proposed for an exercise (`LoadDropRule`): the line that explains it on the card, and the loads of the
/// last time, which « Remettre » restores in one gesture. It is only a proposal.
public struct LiveLoadDrop: Sendable, Equatable, Codable {
    /// « Reprise après 5 semaines : −15 % ».
    public var text: String
    /// The proposals without the drop, working set by working set: the load of the last time (current deload included), never
    /// the increase it would have earned, and the proposed reps.
    public var originalSets: [ProposedSet]
    /// The planned working sets, in the order of `originalSets`: « Remettre » finds each set by its identity, even after a set
    /// was deleted. `nil`: read from before, set *n* takes proposal *n*.
    public var setIDs: [UUID]?

    public init(text: String, originalSets: [ProposedSet], setIDs: [UUID]? = nil) {
        self.text = text
        self.originalSets = originalSets
        self.setIDs = setIDs
    }

    /// What « Remettre » puts back on the set `id`, at the place `position` among the working sets.
    func original(for id: UUID, position: Int) -> ProposedSet? {
        let index = setIDs.map { $0.firstIndex(of: id) } ?? position
        guard let index, originalSets.indices.contains(index) else { return nil }
        return originalSets[index]
    }

    /// The load before the drop when all sets share it: the « 80 kg » of « Remettre 80 kg ».
    public var originalWeightKg: Double? {
        let weights = Set(originalSets.compactMap(\.weightKg))
        return weights.count == 1 ? weights.first : nil
    }
}

extension LiveSessionPlanner {
    /// What the planner reads from the last sessions of an exercise: the break since the last time, the repeated failures, the
    /// session before the last time and the note to carry over. `recent` goes from the most recent to the oldest, deloads
    /// included.
    struct Recall {
        var recent: [RecentExerciseSession]
        var start: Date
        var calendar: Calendar

        /// The calendar days since the last session with the exercise, counted like the plateau, `nil` with none.
        var daysSinceLast: Int? {
            recent.first.map { LoadDropRule.calendarDays(from: $0.startedAt, to: start, calendar: calendar) }
        }

        /// The note of the last session with the exercise: the next session carries it over, editable.
        var pinnedNote: String? { recent.first?.note }

        func drop(for exercise: RoutineExercise, tracksDuration: Bool, plateau: Bool, painReturn: Bool = false,
                  illnessReturn: Bool = false) -> LoadDrop? {
            LoadDropRule.drop(daysSinceLast: daysSinceLast, recentSets: recent.filter { !$0.isDeloaded }.map(\.sets),
                              exercise: exercise, tracksDuration: tracksDuration, plateau: plateau, painReturn: painReturn,
                              illnessReturn: illnessReturn)
        }

        /// The sets of the non-deload session before the one of `lastSets` (« la dernière fois », found by its sets), empty without
        /// it: they say whether a max done at a hard RPE was already confirmed (`LoadProgression`).
        func sets(before lastSets: [WorkoutSet]) -> [WorkoutSet] {
            Self.sessionBefore(lastSets, in: recent)?.sets ?? []
        }

        /// The non-deload session before the one of `lastSets` in `recent`, `nil` without it.
        static func sessionBefore(_ lastSets: [WorkoutSet], in recent: [RecentExerciseSession]) -> RecentExerciseSession? {
            let undeloaded = recent.filter { !$0.isDeloaded }
            guard !lastSets.isEmpty, let index = undeloaded.firstIndex(where: { $0.sets.map(\.id) == lastSets.map(\.id) }),
                  undeloaded.indices.contains(index + 1) else { return nil }
            return undeloaded[index + 1]
        }
    }

    // swiftlint:disable function_parameter_count
    /// The proposed sets with the day's drop, if there is one: only for an external load, and only when it drops more than the
    /// current deload (`loadFactor`), which otherwise is enough. `proposed`: the sets already passed through the deload.
    /// « Remettre » restores their reps with the load of the last time (`restoredSets`).
    static func applyingDrop(_ drop: LoadDrop?, to proposed: [ProposedSet], routineExercise: RoutineExercise,
                             lastSets: [WorkoutSet], loadKind: LoadKind, tracksDuration: Bool, incrementKg: Double,
                             rounding: WeightRounding, loadFactor: Double) -> (sets: [ProposedSet], drop: LiveLoadDrop?) {
        guard let drop, loadKind == .external, drop.factor < loadFactor,
              let lowered = LoadDropRule.lowered(proposed, lastSets: lastSets, exercise: routineExercise,
                                                 tracksDuration: tracksDuration, drop: drop, incrementKg: incrementKg,
                                                 rounding: rounding) else { return (proposed, nil) }
        let restored = restoredSets(proposed, lastSets: lastSets, incrementKg: incrementKg, rounding: rounding,
                                    loadFactor: loadFactor)
        return (lowered, LiveLoadDrop(text: drop.text, originalSets: restored))
    }
    // swiftlint:enable function_parameter_count

    /// What « Remettre » puts back: set *n* takes the load of set *n* of the last time (the last set for lack of better),
    /// multiplied by the current deload, with the proposed reps. If the last time had reached the top of the range, the
    /// increase is not restored: « l'ancien poids », 80 kg, not 82.5 kg. A set without a reference load keeps its proposal.
    static func restoredSets(_ proposed: [ProposedSet], lastSets: [WorkoutSet], incrementKg: Double, rounding: WeightRounding,
                             loadFactor: Double) -> [ProposedSet] {
        proposed.enumerated().map { index, set in
            let reference = lastSets.indices.contains(index) ? lastSets[index] : lastSets.last
            guard let lastKg = reference?.actualWeightKg, lastKg > 0 else { return set }
            var restored = set
            restored.weightKg = scaled([ProposedSet(weightKg: lastKg, reps: nil)], by: loadFactor, increment: incrementKg,
                                       rounding: rounding).first?.weightKg ?? lastKg
            restored.isIncrease = false
            return restored
        }
    }
}

extension WorkoutRepository {
    /// The last sessions of an exercise that the planner reads (`WorkoutRepository.recentSessions`): at least
    /// `ActiveSessionService.recentSessionCount`, for the break and the repeated failures, and enough to reach the non-deload
    /// session before « la dernière fois » (`lastSets`), which says whether a max done at a hard RPE was already confirmed. After
    /// a deload week, it is farther back than the last three sessions: the read doubles until it, or to the end of the history.
    public func planningSessions(for exercise: ExerciseReference, startedBefore date: Date,
                                 lastSets: [WorkoutSet]) async throws -> [RecentExerciseSession] {
        var limit = ActiveSessionService.recentSessionCount
        while true {
            let recent = try await recentSessions(for: exercise, startedBefore: date, limit: limit)
            if recent.count < limit || lastSets.isEmpty
                || LiveSessionPlanner.Recall.sessionBefore(lastSets, in: recent) != nil { return recent }
            limit *= 2
        }
    }
}
