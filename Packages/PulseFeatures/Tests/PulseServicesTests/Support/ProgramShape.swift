import Foundation
import PulseDomain

/// A program without what a link does not carry: identifiers, dates, the template it came from. Two programs with the
/// same shape are the same program to the person who reads them.
struct ProgramShape: Equatable {
    struct Day: Equatable {
        var name: String
        var kind: RoutineDayKind
        var runType: RunType?
        var runTargetMinutes: Int?
        var runTargetKm: Double?
        var runIntervals: IntervalWorkout?
        var exercises: [Exercise]
    }

    struct Exercise: Equatable {
        var order: Int
        /// The catalog identifier, or the custom exercise itself without its identifier and its dates.
        var catalogID: String?
        var custom: Custom?
        var sets: Int
        var repsMin: Int
        var repsMax: Int
        var targetRPE: Double
        var restSeconds: Int
        var supersetGroup: Int?
        var setTargets: [SetTarget]?
    }

    struct Custom: Equatable {
        var name: String
        var primaryMuscle: Muscle
        var secondaryMuscles: [Muscle]
        var equipment: Equipment
        var pattern: MovementPattern
        var region: BodyRegion
        var isUnilateral: Bool
        var defaultIncrementKg: Double
        var defaultRestSeconds: Int
        var loadKind: LoadKind
        var isCompound: Bool
        var tracksDuration: Bool

        init(_ exercise: UserExercise) {
            name = exercise.name
            primaryMuscle = exercise.primaryMuscle
            secondaryMuscles = exercise.secondaryMuscles
            equipment = exercise.equipment
            pattern = exercise.pattern
            region = exercise.region
            isUnilateral = exercise.isUnilateral
            defaultIncrementKg = exercise.defaultIncrementKg
            defaultRestSeconds = exercise.defaultRestSeconds
            loadKind = exercise.loadKind
            isCompound = exercise.isCompound
            tracksDuration = exercise.tracksDuration
        }
    }

    var name: String
    var sessionsPerWeek: Int
    /// The position of the day of each weekday.
    var week: [Int?]
    var days: [Day]
    var isArchived: Bool
    var hasBlock: Bool

    /// `userExercises` are the custom exercises the rows of `program` may name.
    init(_ program: Program, userExercises: [UserExercise]) {
        let custom = Dictionary(userExercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        name = program.name
        sessionsPerWeek = program.sessionsPerWeek
        week = program.weekLayout.map { id in id.flatMap { id in program.days.firstIndex { $0.id == id } } }
        days = program.days.map { day in
            Day(name: day.name, kind: day.kind, runType: day.runType, runTargetMinutes: day.runTargetMinutes,
                runTargetKm: day.runTargetKm, runIntervals: day.runIntervals,
                exercises: day.exercises.map { exercise in
                    Exercise(order: exercise.order, catalogID: exercise.exercise.contentID,
                             custom: exercise.exercise.userID.flatMap { custom[$0] }.map(Custom.init),
                             sets: exercise.sets, repsMin: exercise.repsMin, repsMax: exercise.repsMax,
                             targetRPE: exercise.targetRPE, restSeconds: exercise.restSeconds,
                             supersetGroup: exercise.supersetGroup, setTargets: exercise.setTargets)
                })
        }
        isArchived = program.isArchived
        hasBlock = program.block != nil
    }
}
