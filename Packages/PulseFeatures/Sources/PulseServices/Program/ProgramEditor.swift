import Foundation
import PulseDomain

/// Edits a program without saving it: each function returns a copy whose `updatedAt` is `now`.
/// `sessionsPerWeek` is always recomputed from the template week.
public enum ProgramEditor {
    public static func emptyProgram(name: String, now: Date) -> Program {
        Program(name: name, sessionsPerWeek: 0, weekLayout: [UUID?](repeating: nil, count: Weekday.allCases.count),
                days: [], createdAt: now, updatedAt: now)
    }

    /// Puts `dayID` (or a rest day, if `nil`) on `weekday`. A day the program does not know leaves everything unchanged.
    public static func assign(_ dayID: UUID?, to weekday: Weekday, in program: Program, now: Date) -> Program {
        if let dayID, !program.days.contains(where: { $0.id == dayID }) { return program }
        var result = program
        result.weekLayout = week(of: program)
        result.weekLayout[weekday.index] = dayID
        return finished(result, now: now)
    }

    /// Adds a strength day at the end of the program.
    public static func addDay(named name: String, exercises: [RoutineExercise], to program: Program,
                              now: Date) -> (program: Program, dayID: UUID) {
        var result = program
        let day = RoutineEditor.normalized(RoutineDay(order: program.days.count, name: name, kind: .strength, exercises: exercises))
        result.days.append(day)
        return (finished(result, now: now), day.id)
    }

    /// Adds a run day at the end of the program: with no other detail, an easy 30 min run, ready to go.
    public static func addRunDay(type: RunType = RunDayRules.defaultType, goal: RunGoal? = nil, to program: Program,
                                 now: Date) -> (program: Program, dayID: UUID) {
        var result = program
        let day = RunDayEditor.make(type: type, goal: goal, order: program.days.count)
        result.days.append(day)
        return (finished(result, now: now), day.id)
    }

    /// Replaces the day with the same identifier, in place. An unknown day leaves everything unchanged.
    public static func replaceDay(_ day: RoutineDay, in program: Program, now: Date) -> Program {
        guard let index = program.days.firstIndex(where: { $0.id == day.id }) else { return program }
        var result = program
        result.days[index] = day.kind == .run ? RunDayEditor.normalized(day) : RoutineEditor.normalized(day)
        return finished(result, now: now)
    }

    /// Removes the day from the program and from the template week, then renumbers the others.
    public static func removeDay(id: UUID, from program: Program, now: Date) -> Program {
        var result = program
        result.days.removeAll { $0.id == id }
        result.weekLayout = week(of: program).map { $0 == id ? nil : $0 }
        return finished(result, now: now)
    }

    /// Copies the day to the end of the program, named « … (copie) » and with new identifiers.
    public static func duplicateDay(id: UUID, in program: Program, now: Date) -> Program {
        guard let source = program.days.first(where: { $0.id == id }) else { return program }
        var copy = source
        copy.id = UUID()
        copy.name = String(localized: "\(source.name) (copie)", bundle: .module)
        copy.exercises = source.exercises.map { exercise in
            var duplicate = exercise
            duplicate.id = UUID()
            return duplicate
        }
        var result = program
        result.days.append(copy)
        return finished(result, now: now)
    }

    /// Renames the program; an empty name keeps the old one.
    public static func rename(_ program: Program, to name: String, now: Date) -> Program {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var result = program
        if !trimmed.isEmpty { result.name = trimmed }
        return finished(result, now: now)
    }

    /// Organizes the program into a block (#247), or removes it with `nil`. The duration is clamped to 4 to 8 weeks.
    public static func setBlock(_ block: TrainingBlock?, in program: Program, now: Date) -> Program {
        var result = program
        result.block = block.map { TrainingBlock(weeks: $0.weeks, startDayKey: $0.startDayKey) }
        return finished(result, now: now)
    }

    /// The template week reduced to 7 entries, Monday to Sunday.
    private static func week(of program: Program) -> [UUID?] {
        let count = Weekday.allCases.count
        return Array((program.weekLayout + [UUID?](repeating: nil, count: count)).prefix(count))
    }

    private static func finished(_ program: Program, now: Date) -> Program {
        var result = program
        for index in result.days.indices { result.days[index].order = index }
        result.weekLayout = week(of: result)
        result.sessionsPerWeek = result.weekLayout.compactMap { $0 }.count
        result.updatedAt = now
        return result
    }
}
