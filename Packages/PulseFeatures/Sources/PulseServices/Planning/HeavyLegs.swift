import Foundation
import PulseDomain

/// Says whether a session is « jambes lourdes » (heavy legs, spec M6 §9): more than half of its working sets target the
/// quadriceps, hamstrings or glutes, through one of their main muscles.
public enum HeavyLegs {
    static let legMuscles: Set<Muscle> = [.quads, .hamstrings, .glutes]

    /// The routine's sets: a run day is never « jambes lourdes ».
    public static func isHeavy(_ day: RoutineDay, directory: ExerciseDirectory) -> Bool {
        guard day.kind == .strength else { return false }
        return isHeavy(day.exercises.map { ($0.exercise, max(0, $0.sets)) }, directory: directory)
    }

    /// The recorded non-warm-up sets of a strength session.
    public static func isHeavy(_ session: WorkoutSession, directory: ExerciseDirectory) -> Bool {
        guard session.kind == .strength else { return false }
        return isHeavy(session.sets.filter { $0.setType != .warmup }.map { ($0.exercise, 1) }, directory: directory)
    }

    /// The routine's sets that target the legs; 0 for a run day. Breaks the tie between two heavy legs sessions.
    public static func legSets(_ day: RoutineDay, directory: ExerciseDirectory) -> Int {
        guard day.kind == .strength else { return 0 }
        return legSets(day.exercises.map { ($0.exercise, max(0, $0.sets)) }, directory: directory)
    }

    private static func isHeavy(_ sets: [(ExerciseReference, Int)], directory: ExerciseDirectory) -> Bool {
        let total = sets.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return false }
        return legSets(sets, directory: directory) * 2 > total
    }

    private static func legSets(_ sets: [(ExerciseReference, Int)], directory: ExerciseDirectory) -> Int {
        sets.reduce(0) { count, entry in
            let muscles = directory.info(entry.0)?.primaryMuscles ?? []
            return legMuscles.isDisjoint(with: muscles) ? count : count + entry.1
        }
    }
}
