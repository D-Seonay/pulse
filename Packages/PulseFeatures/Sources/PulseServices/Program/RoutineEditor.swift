import Foundation
import PulseDomain

/// Edits the exercises of a routine day without saving it: each function returns a copy of the day.
/// After each operation, `order` runs from 0 to n-1, superset groups from 1 to k, and a group keeps only its consecutive
/// members (a member left alone drops out). An inverted range is always put right: `repRange(forSet:)` would crash.
public enum RoutineEditor {
    /// The rest for an exercise the directory does not know.
    static let fallbackRestSeconds = 90
    /// A superset goes from a pair to a circuit of five consecutive exercises, as in the bundled programs.
    public static let maxSupersetSize = 5

    /// Adds `references` at the end of the day, with the default target from `RoutineRules.defaultTarget(for:)`, RPE 8, and the
    /// exercise's default rest clamped to the bounds of `RoutineRules`.
    public static func add(_ references: [ExerciseReference], to day: RoutineDay, directory: ExerciseDirectory) -> RoutineDay {
        var result = day
        for reference in references {
            let info = directory.info(reference)
            let target = RoutineRules.defaultTarget(for: info)
            result.exercises.append(RoutineExercise(
                order: result.exercises.count, exercise: reference, sets: target.sets, repsMin: target.range.lowerBound,
                repsMax: target.range.upperBound, targetRPE: 8,
                restSeconds: RoutineRules.routineRest(info?.defaultRestSeconds ?? fallbackRestSeconds)))
        }
        return normalized(result)
    }

    /// The range for an exercise added outside cardio: 8 to 12 reps, 30 to 60 s for a held exercise. It is also used when a
    /// replacement is not counted like the replaced exercise (seconds versus reps).
    static func defaultRange(tracksDuration: Bool) -> ClosedRange<Int> {
        tracksDuration ? 30...60 : 8...12
    }

    public static func move(fromOffsets offsets: IndexSet, toOffset destination: Int, in day: RoutineDay) -> RoutineDay {
        guard !offsets.isEmpty, offsets.allSatisfy({ day.exercises.indices.contains($0) }) else { return day }
        let moved = offsets.map { day.exercises[$0] }
        var remaining = day.exercises.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        let clamped = min(max(destination, 0), day.exercises.count)
        let insertion = clamped - offsets.filter { $0 < clamped }.count
        remaining.insert(contentsOf: moved, at: insertion)
        var result = day
        result.exercises = remaining
        return normalized(result)
    }

    public static func remove(at index: Int, from day: RoutineDay) -> RoutineDay {
        guard day.exercises.indices.contains(index) else { return day }
        var result = day
        result.exercises.remove(at: index)
        return normalized(result)
    }

    /// Links exercise `index` to the next one, or separates them. If already in the same group, the group is cut between the
    /// two: a member left alone drops out. Otherwise, the free exercise joins the neighboring group, or the two groups merge,
    /// as long as the resulting group does not exceed `maxSupersetSize` exercises.
    public static func toggleSuperset(at index: Int, in day: RoutineDay) -> RoutineDay {
        guard day.exercises.indices.contains(index), day.exercises.indices.contains(index + 1) else { return day }
        var result = day
        let groups = day.exercises.map(\.supersetGroup)
        if let first = groups[index], first == groups[index + 1] {
            let fresh = (groups.compactMap { $0 }.max() ?? 0) + 1
            for position in (index + 1)...block(containing: index + 1, in: groups).upperBound {
                result.exercises[position].supersetGroup = fresh
            }
        } else {
            guard canLink(at: index, in: day) else { return day }
            let group = groups[index] ?? groups[index + 1] ?? (groups.compactMap { $0 }.max() ?? 0) + 1
            let linked = block(containing: index, in: groups).lowerBound...block(containing: index + 1, in: groups).upperBound
            for position in linked { result.exercises[position].supersetGroup = group }
        }
        return normalized(result)
    }

    /// True when exercise `index` can be linked to the next one: there is one, they are not already together, and the
    /// resulting group does not exceed `maxSupersetSize` exercises.
    public static func canLink(at index: Int, in day: RoutineDay) -> Bool {
        guard day.exercises.indices.contains(index), day.exercises.indices.contains(index + 1) else { return false }
        let groups = day.exercises.map(\.supersetGroup)
        if let first = groups[index], first == groups[index + 1] { return false }
        let size = block(containing: index, in: groups).count + block(containing: index + 1, in: groups).count
        return size <= maxSupersetSize
    }

    /// The positions of the consecutive group that contains `index`; the exercise alone if it is in no group.
    private static func block(containing index: Int, in groups: [Int?]) -> ClosedRange<Int> {
        guard let group = groups[index] else { return index...index }
        var start = index
        while start > 0, groups[start - 1] == group { start -= 1 }
        var end = index
        while end + 1 < groups.count, groups[end + 1] == group { end += 1 }
        return start...end
    }

    /// Sets the number of sets (at least 1); the per-set ranges follow, repeating the last one.
    public static func setSets(_ count: Int, at index: Int, in day: RoutineDay) -> RoutineDay {
        edit(day, at: index) { exercise in
            exercise.sets = max(1, count)
            guard var targets = exercise.setTargets else { return }
            targets = Array(targets.prefix(exercise.sets))
            let last = targets.last ?? SetTarget(repsMin: exercise.repsMin, repsMax: exercise.repsMax).ordered
            while targets.count < exercise.sets { targets.append(last) }
            exercise.setTargets = targets
            syncRange(&exercise)
        }
    }

    /// Enabled, each set gets the exercise's range; disabled, the exercise's range covers all the sets.
    public static func setPerSetTargets(_ enabled: Bool, at index: Int, in day: RoutineDay) -> RoutineDay {
        edit(day, at: index) { exercise in
            if enabled, exercise.setTargets == nil {
                let range = SetTarget(repsMin: exercise.repsMin, repsMax: exercise.repsMax).ordered
                exercise.setTargets = Array(repeating: range, count: exercise.sets)
                exercise.repsMin = range.repsMin
                exercise.repsMax = range.repsMax
            } else if !enabled {
                syncRange(&exercise)
                exercise.setTargets = nil
            }
        }
    }

    /// Sets the range of set `set` (from 0). The following sets that had the same range take it too, as in a ramp entered
    /// from top to bottom; those set differently stay. The exercise covers the min and the max of its sets.
    public static func updateSetTarget(_ target: SetTarget, set: Int, at index: Int, in day: RoutineDay) -> RoutineDay {
        edit(day, at: index) { exercise in
            guard let targets = exercise.setTargets, targets.indices.contains(set) else { return }
            let previous = targets[set]
            let updated = target.ordered
            exercise.setTargets = targets.enumerated().map { position, current in
                position == set || (position > set && current == previous) ? updated : current
            }
            syncRange(&exercise)
        }
    }

    /// The day with `order` and the supersets put back in shape.
    static func normalized(_ day: RoutineDay) -> RoutineDay {
        var result = day
        for position in result.exercises.indices { result.exercises[position].order = position }
        let groups = renumberedGroups(result.exercises.map(\.supersetGroup))
        for position in result.exercises.indices { result.exercises[position].supersetGroup = groups[position] }
        return result
    }

    /// Keeps only runs of at least two consecutive exercises of the same group, numbered from 1 to k.
    private static func renumberedGroups(_ groups: [Int?]) -> [Int?] {
        var renumbered = [Int?](repeating: nil, count: groups.count)
        var next = 1
        var start = 0
        while start < groups.count {
            var end = start + 1
            while end < groups.count, groups[end] == groups[start] { end += 1 }
            if groups[start] != nil, end - start >= 2 {
                for position in start..<end { renumbered[position] = next }
                next += 1
            }
            start = end
        }
        return renumbered
    }

    private static func edit(_ day: RoutineDay, at index: Int, _ change: (inout RoutineExercise) -> Void) -> RoutineDay {
        guard day.exercises.indices.contains(index) else { return day }
        var result = day
        change(&result.exercises[index])
        return result
    }

    /// Aligns the exercise's range with the min and the max of its sets.
    private static func syncRange(_ exercise: inout RoutineExercise) {
        guard let targets = exercise.setTargets, let low = targets.map(\.repsMin).min(), let high = targets.map(\.repsMax).max() else {
            return
        }
        exercise.repsMin = low
        exercise.repsMax = high
    }
}

extension SetTarget {
    /// The same range, bounds in order.
    var ordered: SetTarget {
        SetTarget(repsMin: min(repsMin, repsMax), repsMax: max(repsMin, repsMax))
    }
}
