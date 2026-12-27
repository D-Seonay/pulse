import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

/// What the tests of a received link share: a reader on the bundled catalog, rows and custom exercises written in one
/// line, and the program the reader makes of them.
protocol ReceivedLinkTesting {}

extension ReceivedLinkTesting {
    var later: Date { TestClock.date("2026-12-27T10:00") }
    var reader: ProgramLinkReader { ProgramLinkReader(library: .bundled) }
    /// 2^53 − 1: the largest whole number a link can hold.
    var largest: Int { 9_007_199_254_740_991 }

    func row(_ id: String = "push-up", sets: Int = 3, _ repsMin: Int = 8, _ repsMax: Int = 12, rpe: Double = 8,
             rest: Int = 90, group: Int? = nil, targets: [SetTarget]? = nil) -> SharedProgramExercise {
        SharedProgramExercise(reference: .catalog(id), sets: sets, repsMin: repsMin, repsMax: repsMax, targetRPE: rpe,
                              restSeconds: rest, supersetGroup: group, setTargets: targets)
    }

    func custom(_ name: String = "Tirage", timed: Bool = false, increment: Double? = 2.5, rest: Int? = 90) -> SharedCustomExercise {
        SharedCustomExercise(name: name, primaryMuscle: .lats, equipment: .cable, pattern: .verticalPull, region: .upper,
                             tracksDuration: timed, incrementKg: increment, restSeconds: rest)
    }

    func received(_ rows: [SharedProgramExercise], customExercises: [SharedCustomExercise?] = []) throws -> ReceivedProgram {
        let content = SharedProgram(name: "Test", week: [0, nil, nil, nil, nil, nil, nil],
                                    days: [SharedProgramDay(name: "Jour", content: .strength(rows))], customExercises: customExercises)
        return try #require(reader.receive(content, now: later))
    }

    func exercises(_ rows: [SharedProgramExercise], customExercises: [SharedCustomExercise?] = []) throws -> [RoutineExercise] {
        let received = try received(rows, customExercises: customExercises)
        return try #require(received.program.days.first).exercises
    }

    func runDay(_ run: SharedProgramRun) throws -> RoutineDay {
        let content = SharedProgram(name: "Test", week: [0, nil, nil, nil, nil, nil, nil],
                                    days: [SharedProgramDay(name: "Course", content: .run(run))])
        let received = try #require(reader.receive(content, now: later))
        return try #require(received.program.days.first)
    }
}
