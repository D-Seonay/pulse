import Foundation

/// Writes a `SharedProgram` as the JSON of a version 1 link (§5.2), with every default left out: a link is typed into a
/// message, each character counts.
enum SharedProgramWriter {
    static func json(for program: SharedProgram) -> [String: Any] {
        var content: [String: Any] = [
            "n": program.name,
            "w": program.week.map { $0.map { $0 as Any } ?? NSNull() },
            "d": program.days.map(day)
        ]
        if !program.customExercises.isEmpty {
            content["c"] = program.customExercises.map { $0.map(customExercise) ?? [:] }
        }
        return content
    }

    private static func day(_ day: SharedProgramDay) -> [String: Any] {
        switch day.content {
        case .strength(let exercises): ["n": day.name, "x": exercises.map(row)]
        case .run(let run): ["n": day.name, "r": self.run(run)]
        }
    }

    /// `[exercise, sets, repsMin, repsMax, targetRPE, restSeconds, supersetGroup, setTargets]`: the last two only when given.
    private static func row(_ exercise: SharedProgramExercise) -> [Any] {
        let reference: Any = switch exercise.reference {
        case .catalog(let identifier): identifier
        case .custom(let index): index
        }
        var row: [Any] = [reference, exercise.sets, exercise.repsMin, exercise.repsMax, finite(exercise.targetRPE), exercise.restSeconds]
        if let setTargets = exercise.setTargets {
            row.append(exercise.supersetGroup.map { $0 as Any } ?? NSNull())
            row.append(setTargets.map { [$0.repsMin, $0.repsMax] })
        } else if let supersetGroup = exercise.supersetGroup {
            row.append(supersetGroup)
        }
        return row
    }

    private static func run(_ run: SharedProgramRun) -> [String: Any] {
        var planned: [String: Any] = ["y": run.type]
        if let minutes = run.minutes { planned["m"] = minutes }
        if let kilometers = run.kilometers { planned["km"] = finite(kilometers) }
        if let intervals = run.intervals {
            var guided: [String: Any] = ["wu": intervals.warmupMinutes, "n": intervals.repetitions,
                                         "rec": intervals.recoverySeconds, "cd": intervals.cooldownMinutes]
            switch intervals.effort {
            case .seconds(let seconds): guided["es"] = seconds
            case .meters(let meters): guided["em"] = meters
            }
            planned["i"] = guided
        }
        return planned
    }

    private static func customExercise(_ exercise: SharedCustomExercise) -> [String: Any] {
        var entry: [String: Any] = [
            "n": exercise.name, "pm": exercise.primaryMuscle.rawValue, "eq": exercise.equipment.rawValue,
            "pa": exercise.pattern.rawValue, "rg": exercise.region.rawValue
        ]
        if !exercise.secondaryMuscles.isEmpty { entry["sm"] = exercise.secondaryMuscles.map(\.rawValue) }
        if exercise.loadKind != .external { entry["lk"] = exercise.loadKind.rawValue }
        if exercise.isUnilateral { entry["un"] = true }
        if exercise.isCompound { entry["co"] = true }
        if exercise.tracksDuration { entry["td"] = true }
        if let incrementKg = exercise.incrementKg { entry["inc"] = finite(incrementKg) }
        if let restSeconds = exercise.restSeconds { entry["rs"] = restSeconds }
        return entry
    }

    /// JSON has no way to write a number that is not finite: zero keeps the link valid.
    private static func finite(_ number: Double) -> Double {
        number.isFinite ? number : 0
    }
}
