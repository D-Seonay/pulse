import Foundation
import PulseDomain

/// Turns a completed session into a routine day (spec M4 §12).
public enum RoutineFromSession {
    /// A session that deviates by more than this margin between its sets gets a per-set range.
    private static let perSetSpread = 3
    /// The target gap between the two bounds of a single range.
    private static let singleRangeWidth = 4
    /// The width of a cardio machine's range, in seconds.
    private static let cardioRangeWidth = 300
    private static let rampThreshold = 10

    public static func day(from session: WorkoutSession, directory: ExerciseDirectory, order: Int) -> RoutineDay {
        var references: [ExerciseReference] = []
        var setsByReference: [ExerciseReference: [WorkoutSet]] = [:]
        for set in session.sets.sorted(by: { $0.order < $1.order }) where set.setType != .warmup {
            if setsByReference[set.exercise] == nil { references.append(set.exercise) }
            setsByReference[set.exercise, default: []].append(set)
        }
        let exercises = references.enumerated().map { position, reference in
            exercise(at: position, reference: reference, sets: setsByReference[reference] ?? [], directory: directory)
        }
        let day = RoutineDay(order: order, name: session.title, kind: .strength,
                             exercises: pairedSupersets(exercises, sets: setsByReference, references: references))
        return RoutineEditor.normalized(day)
    }

    /// Sets, reps, seconds and rest are clamped to the bounds of `RoutineRules`: the routine saves as is.
    /// A held exercise keeps a single range: gaps of a few seconds do not make a per-set progression.
    private static func exercise(at position: Int, reference: ExerciseReference, sets: [WorkoutSet],
                                 directory: ExerciseDirectory) -> RoutineExercise {
        let info = directory.info(reference)
        let held = info?.tracksDuration ?? false
        let bounds = held ? RoutineRules.seconds : RoutineRules.reps
        let count = min(sets.count, RoutineRules.sets.upperBound)
        let performed = sets.compactMap { held ? $0.durationSeconds : $0.actualReps }.filter { $0 > 0 }
        let values = performed.prefix(count).map { min(max($0, bounds.lowerBound), bounds.upperBound) }
        let fallback = RoutineRules.defaultTarget(for: info).range
        var exercise = RoutineExercise(
            order: position, exercise: reference, sets: count, repsMin: fallback.lowerBound, repsMax: fallback.upperBound,
            targetRPE: 8, restSeconds: RoutineRules.routineRest(info?.defaultRestSeconds ?? RoutineEditor.fallbackRestSeconds))
        guard let low = values.min(), let high = values.max() else { return exercise }
        if !held, high - low > perSetSpread, performed.count == sets.count {
            exercise.setTargets = values.map(perSetRange)
            exercise.repsMin = exercise.setTargets?.map(\.repsMin).min() ?? low
            exercise.repsMax = exercise.setTargets?.map(\.repsMax).max() ?? high
        } else {
            // A cardio machine keeps five minutes of margin under its longest set, not four seconds.
            let width = info?.pattern.isCardio == true ? cardioRangeWidth : singleRangeWidth
            exercise.repsMin = max(bounds.lowerBound, min(low, high - width))
            exercise.repsMax = high
        }
        return exercise
    }

    private static func perSetRange(_ reps: Int) -> SetTarget {
        reps >= rampThreshold
            ? SetTarget(repsMin: max(1, reps - 2), repsMax: reps)
            : SetTarget(repsMin: max(1, reps - 1), repsMax: reps + 1)
    }

    /// Takes over the session's supersets: consecutive exercises that share a group, from two to
    /// `RoutineEditor.maxSupersetSize`, form a group. A longer group is cut into pieces of that size.
    private static func pairedSupersets(_ exercises: [RoutineExercise], sets: [ExerciseReference: [WorkoutSet]],
                                        references: [ExerciseReference]) -> [RoutineExercise] {
        let groups = references.map { sets[$0]?.compactMap(\.supersetGroup).first }
        var result = exercises
        var start = 0
        var next = 1
        while start < result.count {
            var end = start + 1
            while end < result.count, end - start < RoutineEditor.maxSupersetSize, groups[start] != nil,
                  groups[end] == groups[start] { end += 1 }
            if end - start >= 2 {
                for position in start..<end { result[position].supersetGroup = next }
                next += 1
            }
            start = end
        }
        return result
    }
}
