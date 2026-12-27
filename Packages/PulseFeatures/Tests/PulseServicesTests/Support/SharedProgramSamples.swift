import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

/// Programs to share in the tests.
enum SharedProgramSamples {
    static let templateIDs = ["full-body", "hyrox", "ppl-3", "ppl-6", "runner-strength", "upper-lower"]

    static func template(_ id: String, now: Date) throws -> Program {
        Program(template: try #require(ContentLibrary.bundled.programTemplate(id: id), "No template is named « \(id) »"), now: now)
    }

    /// A custom exercise counted in time, archived since it was put in the program.
    static func hold(now: Date) -> UserExercise {
        UserExercise(name: "Gainage sur ballon", primaryMuscle: .abs, secondaryMuscles: [.obliques], equipment: .bodyweight,
                     pattern: .coreStability, region: .core, isUnilateral: true, defaultIncrementKg: 1, defaultRestSeconds: 45,
                     loadKind: .bodyweight, tracksDuration: true, isArchived: true, createdAt: now, updatedAt: now)
    }

    static func pull(now: Date) -> UserExercise {
        UserExercise(name: "Tirage maison", primaryMuscle: .lats, secondaryMuscles: [.biceps], equipment: .cable,
                     pattern: .verticalPull, region: .upper, isUnilateral: false, defaultIncrementKg: 2.5, defaultRestSeconds: 90,
                     isCompound: true, createdAt: now, updatedAt: now)
    }

    /// « Maison »: a superset of two, a held exercise, ranges per set, two custom exercises (one counted in time and
    /// archived), guided intervals, a run in kilometers and a day no weekday schedules. Every number is one the editor
    /// allows, so the program comes back from a link as it left. `userExercises` also holds an exercise the program does
    /// not use, and lists them in another order than the program does.
    static func homeProgram(now: Date) -> (program: Program, userExercises: [UserExercise]) {
        let hold = hold(now: now)
        let pull = pull(now: now)
        let unused = UserExercise(name: "Jamais au programme", primaryMuscle: .calves, secondaryMuscles: [], equipment: .machine,
                                  pattern: .calfRaise, region: .lower, isUnilateral: false, defaultIncrementKg: 5,
                                  defaultRestSeconds: 60, createdAt: now, updatedAt: now)
        let circuit = RoutineDay(order: 0, name: "Circuit", kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: .user(id: hold.id), sets: 3, repsMin: 30, repsMax: 60, targetRPE: 7, restSeconds: 0,
                            supersetGroup: 1),
            RoutineExercise(order: 1, exercise: .content(id: "plank"), sets: 3, repsMin: 30, repsMax: 60, targetRPE: 7,
                            restSeconds: 60, supersetGroup: 1),
            RoutineExercise(order: 2, exercise: .user(id: pull.id), sets: 3, repsMin: 6, repsMax: 12, targetRPE: 8.5,
                            restSeconds: 120, setTargets: [SetTarget(repsMin: 10, repsMax: 12), SetTarget(repsMin: 8, repsMax: 10),
                                                           SetTarget(repsMin: 6, repsMax: 8)]),
            RoutineExercise(order: 3, exercise: .content(id: "push-up"), sets: 4, repsMin: 8, repsMax: 12, targetRPE: 8,
                            restSeconds: 90),
            RoutineExercise(order: 4, exercise: .user(id: hold.id), sets: 1, repsMin: 45, repsMax: 45, targetRPE: 6, restSeconds: 0)
        ])
        let intervals = RoutineDay(order: 1, name: "Fractionné", kind: .run, runType: .intervals,
                                   runIntervals: IntervalWorkout(warmupMinutes: 10, repetitions: 6, effort: .meters(400),
                                                                 recoverySeconds: 90, cooldownMinutes: 5))
        let long = RoutineDay(order: 2, name: "Sortie longue", kind: .run, runType: .long, runTargetKm: 12)
        let spare = RoutineDay(order: 3, name: "Rappel", kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: .content(id: "pull-up"), sets: 5, repsMin: 3, repsMax: 5, targetRPE: 9, restSeconds: 180)
        ])
        let week = [circuit.id, nil, intervals.id, nil, circuit.id, nil, long.id]
        let program = Program(name: "Maison", sessionsPerWeek: 4, weekLayout: week, days: [circuit, intervals, long, spare],
                              createdAt: now, updatedAt: now)
        return (program, [pull, unused, hold])
    }
}
