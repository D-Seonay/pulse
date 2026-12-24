import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The replacement of an exercise in a session (spec M4 §8.3, §19.3): the alternatives to offer, then the replacement
/// exercise ready to log. Pure: the history, settings and profile are read before the call.
public enum ReplacementPlanner {
    public static let alternativeCount = 3

    /// Up to three alternatives: those the content gives for the exercise, then other exercises of the same movement pattern,
    /// all doable with the profile's equipment and with no risk area the profile declares painful, nor an area of a current
    /// pain (`avoiding`, #245). The exercises of `excluding` (those already done or replaced in the session) are left out.
    public static func alternatives(for reference: ExerciseReference, directory: ExerciseDirectory, profile: UserProfile?,
                                    excluding: Set<ExerciseReference>, avoiding: Set<PainArea> = []) -> [ExerciseInfo] {
        guard let original = directory.info(reference) else { return [] }
        let allowed = (profile?.equipmentAccess ?? .fullGym).allowedEquipment
        let pains = Set(profile?.painAreas ?? []).union(avoiding)
        func isSuitable(_ info: ExerciseInfo) -> Bool {
            info.reference != reference && !excluding.contains(info.reference) && info.isActive
                && allowed.contains(info.equipment) && (info.content?.riskAreas ?? []).allSatisfy { !pains.contains($0) }
        }
        let listed = (original.content?.alternatives ?? []).compactMap { directory.info(.content(id: $0)) }
        let samePattern = directory.active.filter { $0.pattern == original.pattern }
            .sorted { ($0.isCompound == original.isCompound ? 0 : 1, $0.name) < ($1.isCompound == original.isCompound ? 0 : 1, $1.name) }
        var picked: [ExerciseInfo] = []
        for info in listed + samePattern where isSuitable(info) && !picked.contains(where: { $0.reference == info.reference }) {
            picked.append(info)
            if picked.count == alternativeCount { break }
        }
        return picked
    }

    // swiftlint:disable function_parameter_count
    /// The remaining sets of `exercise` moved to `reference`: as many working sets as those that were not validated, the same
    /// range (`targetRange`), the same rest and the same RPE cap. A cardio machine that replaces a loaded exercise, or the
    /// reverse, takes its default target (`RoutineRules.defaultTarget(for:)`). With a history, the proposed values come from
    /// it (§8.1); without, from the load equivalent to the estimated 1RM of the replaced exercise, shown as a proposal to
    /// adjust. `nil` when no set is left to replace. `loadFactor` lowers the loads from the history like at launch (0.9 in
    /// deload); the equivalent load starts from the replaced exercise, already lowered.
    public static func replacement(of exercise: LiveExercise, with reference: ExerciseReference, reason: ReplacementReason,
                                   directory: ExerciseDirectory, history: [WorkoutSet], settings: ExerciseSettings?,
                                   profile: UserProfile?, policy: ProgressionPolicy, loadFactor: Double = 1) -> LiveExercise? {
        let remaining = exercise.sets.filter { $0.setType != .warmup && $0.completedAt == nil }
        guard !remaining.isEmpty else { return nil }
        let info = directory.info(reference)
        let target = RoutineRules.defaultTarget(for: info)
        let sameKind = exercise.showsLoad == !(info?.pattern.isCardio ?? false)
        let range = sameKind ? targetRange(of: remaining, from: exercise, to: info?.tracksDuration ?? false) : target.range
        let routineExercise = RoutineExercise(order: 0, exercise: reference, sets: sameKind ? remaining.count : target.sets,
                                              repsMin: range.lowerBound,
                                              repsMax: range.upperBound, targetRPE: exercise.rpeCap ?? 8,
                                              restSeconds: exercise.restSeconds)
        var replacement = LiveSessionPlanner.exercise(
            reference, directory: directory, history: history, settings: settings, profile: profile, policy: policy,
            workedMuscles: Set(directory.info(exercise.exercise)?.primaryMuscles ?? []), routineExercise: routineExercise,
            loadFactor: loadFactor)
        replacement.restSeconds = exercise.restSeconds
        // A replacement with RPE off has no RPE cap (issue #153).
        replacement.rpeCap = replacement.asksRPE ? exercise.rpeCap : nil
        replacement.supersetGroup = exercise.supersetGroup
        replacement.replacedExercise = exercise.exercise
        replacement.replacementReason = reason
        if history.isEmpty, let load = equivalentLoad(from: exercise, to: replacement, targetReps: range.upperBound,
                                                       directory: directory, profile: profile, settings: settings) {
            replacement.sets = replacement.sets.map { set in
                guard set.setType != .warmup else { return set }
                var estimated = set
                estimated.proposed.weightKg = load
                estimated.weightKg = load
                return estimated
            }
            replacement.dayNote = String(localized: "Remplace \(exercise.name) · charge estimée, à ajuster", bundle: .module)
        } else {
            replacement.dayNote = String(localized: "Remplace \(exercise.name)", bundle: .module)
        }
        return replacement
    }
    // swiftlint:enable function_parameter_count

    /// The range of the remaining sets, in seconds for a held exercise, in reps otherwise. A replacement that is not counted
    /// the same way (seconds versus reps), or sets with no value, take the range of an added exercise
    /// (`RoutineEditor.defaultRange`).
    static func targetRange(of remaining: [LiveSet], from exercise: LiveExercise, to tracksDuration: Bool) -> ClosedRange<Int> {
        let fallback = RoutineEditor.defaultRange(tracksDuration: tracksDuration)
        guard exercise.tracksDuration == tracksDuration else { return fallback }
        let values = remaining.compactMap { set in
            tracksDuration ? (set.proposed.durationSeconds ?? set.durationSeconds) : (set.proposed.reps ?? set.reps)
        }
        guard let low = values.min(), let high = values.max() else { return fallback }
        return low...high
    }

    /// The equivalent load (§8.3): the 1RM estimated from what the replaced exercise was about to do (first remaining set),
    /// otherwise from its best validated set, converted from one equipment to the other, and rounded on the replacement
    /// exercise's bar (saved in `settings`, otherwise guessed). Nothing for a held exercise: a duration is not traded for a load.
    static func equivalentLoad(from original: LiveExercise, to replacement: LiveExercise, targetReps: Int,
                               directory: ExerciseDirectory, profile: UserProfile?, settings: ExerciseSettings? = nil) -> Double? {
        guard original.loadKind == .external, replacement.loadKind == .external,
              !original.tracksDuration, !replacement.tracksDuration,
              let from = directory.info(original.exercise)?.equipment,
              let toInfo = directory.info(replacement.exercise) else { return nil }
        let working = original.sets.filter { $0.setType != .warmup }
        let next = working.first { $0.completedAt == nil }
        let candidates = ([next].compactMap { $0 } + working.filter { $0.completedAt != nil })
        let oneRepMax = candidates.compactMap { set -> Double? in
            guard let weight = set.weightKg ?? set.proposed.weightKg, let reps = set.reps ?? set.proposed.reps else { return nil }
            return OneRepMax.brzycki(weightKg: weight, reps: reps)
        }.max()
        guard let oneRepMax else { return nil }
        return EquivalentLoad.estimate(oneRepMaxKg: oneRepMax, switching: (from, toInfo.equipment), targetReps: targetReps,
                                       rounding: LiveSessionPlanner.rounding(for: toInfo, profile: profile, settings: settings),
                                       incrementKg: replacement.incrementKg)
    }
}
