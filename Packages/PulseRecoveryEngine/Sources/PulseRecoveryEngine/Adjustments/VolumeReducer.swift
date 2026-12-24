import PulseDomain

/// Removes about 20% of the sets of a strength session, keeping the order and identity of the exercises.
/// Members of the same superset lose their sets together (spec M3 §9.3).
/// Each removed set takes its rep target with it: the last one first.
enum VolumeReducer {
    struct Result: Equatable {
        var exercises: [RoutineExercise]
        var removedSets: Int
    }

    static func reduce(_ exercises: [RoutineExercise], by ratio: Double) -> Result {
        let total = exercises.reduce(0) { $0 + $1.sets }
        let target = Int((Double(total) * ratio).rounded())
        let units = makeUnits(exercises)
        var remaining = exercises
        var removed = 0
        var removedThisRound = true
        while removed < target && removedThisRound {
            removedThisRound = false
            for unit in orderedUnits(units, in: remaining) {
                let reducible = unit.allSatisfy { remaining[$0].sets > 1 }
                guard reducible, removed + unit.count <= target else { continue }
                for index in unit {
                    remaining[index].sets -= 1
                    _ = remaining[index].setTargets?.popLast()
                }
                removed += unit.count
                removedThisRound = true
            }
        }
        return Result(exercises: remaining, removedSets: removed)
    }

    /// A single exercise, or the members of the same superset, in order of first appearance.
    private static func makeUnits(_ exercises: [RoutineExercise]) -> [[Int]] {
        var units: [[Int]] = []
        var unitByGroup: [Int: Int] = [:]
        for (index, exercise) in exercises.enumerated() {
            if let group = exercise.supersetGroup, let unitIndex = unitByGroup[group] {
                units[unitIndex].append(index)
            } else {
                if let group = exercise.supersetGroup { unitByGroup[group] = units.count }
                units.append([index])
            }
        }
        return units
    }

    /// Decreasing sets (a unit counts the maximum of its members), then order in the session.
    private static func orderedUnits(_ units: [[Int]], in exercises: [RoutineExercise]) -> [[Int]] {
        let maxSets: [Int] = units.map { unit in unit.map { exercises[$0].sets }.max() ?? 0 }
        let positions: [Int] = units.indices.sorted { lhs, rhs in
            maxSets[lhs] != maxSets[rhs] ? maxSets[lhs] > maxSets[rhs] : lhs < rhs
        }
        return positions.map { units[$0] }
    }
}
