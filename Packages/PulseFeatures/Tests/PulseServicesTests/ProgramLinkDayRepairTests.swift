import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

@Suite("Shared program links: days, runs and custom exercises are repaired")
struct ProgramLinkDayRepairTests: ReceivedLinkTesting {
    // MARK: - Exercises and days

    @Test("a day that loses all its exercises stays, empty")
    func aDayThatLosesAllItsExercisesStays() throws {
        let received = try received([row("exercise-from-a-later-version"), SharedProgramExercise(
            reference: .custom(0), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90)], customExercises: [nil])
        #expect(received.program.days.map(\.name) == ["Jour"])
        #expect(received.program.days[0].exercises.isEmpty)
        #expect(received.droppedExercises == 2)
        #expect(received.program.sessionsPerWeek == 1)
    }

    @Test("an exercise the catalog has retired is still taken")
    func aRetiredExerciseIsTaken() throws {
        var catalog = ContentLibrary.bundled.exercises
        let index = try #require(catalog.firstIndex { $0.id == "push-up" })
        catalog[index].retired = true
        let library = ContentLibrary(catalog: ExerciseCatalog(schemaVersion: 1, contentVersion: "test", exercises: catalog),
                                     templates: ContentLibrary.bundled.programTemplates)
        let content = SharedProgram(name: "Test", week: [0, nil, nil, nil, nil, nil, nil],
                                    days: [SharedProgramDay(name: "Jour", content: .strength([row()]))])
        let received = try #require(ProgramLinkReader(library: library).receive(content, now: later))
        #expect(received.program.days[0].exercises.map(\.exercise.contentID) == ["push-up"])
        #expect(received.droppedExercises == 0)
    }

    @Test("the week follows the days that are left: a weekday of a dropped day becomes a rest day")
    func theWeekFollowsTheDaysThatAreLeft() throws {
        let strength = SharedProgramDay(name: "Force", content: .strength([row()]))
        let tempo = SharedProgramDay(name: "Tempo", content: .run(SharedProgramRun(type: "tempo", minutes: 30)))
        let easy = SharedProgramDay(name: "Footing", content: .run(SharedProgramRun(type: "easy", minutes: 30)))
        let content = SharedProgram(name: "Test", week: [0, 1, 2, nil, 1, nil, nil], days: [strength, tempo, easy])
        let received = try #require(reader.receive(content, now: later))
        let days = received.program.days
        #expect(days.map(\.name) == ["Force", "Footing"])
        #expect(days.map(\.order) == [0, 1])
        #expect(received.program.weekLayout == [days[0].id, nil, days[1].id, nil, nil, nil, nil])
        #expect(received.program.sessionsPerWeek == 2)
        #expect(received.droppedDays == 1)
    }

    @Test("a week that is not seven entries, or that points outside the days, never traps")
    func aWeekOfAnyShape() throws {
        let day = SharedProgramDay(name: "Force", content: .strength([row()]))
        let short = try #require(reader.receive(SharedProgram(name: "Test", week: [0], days: [day]), now: later))
        #expect(short.program.weekLayout == [short.program.days[0].id, nil, nil, nil, nil, nil, nil])
        let long = try #require(reader.receive(SharedProgram(name: "Test", week: Array(repeating: 0, count: 12), days: [day]), now: later))
        #expect(long.program.weekLayout.count == 7)
        #expect(long.program.sessionsPerWeek == 7)
        let outside = try #require(reader.receive(SharedProgram(name: "Test", week: [5, -1, largest, -largest, 0, nil, nil], days: [day]),
                                                  now: later))
        #expect(outside.program.weekLayout == [nil, nil, nil, nil, outside.program.days[0].id, nil, nil])
    }

    // MARK: - Runs

    @Test("a run comes back with one goal within the bounds of the editor: the duration wins over the distance")
    func aRunHasOneGoal() throws {
        let both = try runDay(SharedProgramRun(type: "long", minutes: 50, kilometers: 12))
        #expect(both.runTargetMinutes == 50)
        #expect(both.runTargetKm == nil)
        #expect(both.runType == .long)
        #expect(both.kind == .run)
        #expect(try runDay(SharedProgramRun(type: "easy", kilometers: 0.2)).runTargetKm == 1)
        #expect(try runDay(SharedProgramRun(type: "easy", kilometers: 500)).runTargetKm == 60)
        #expect(try runDay(SharedProgramRun(type: "easy", minutes: 1)).runTargetMinutes == 10)
        #expect(try runDay(SharedProgramRun(type: "easy", minutes: 1_000)).runTargetMinutes == 240)
        let none = try runDay(SharedProgramRun(type: "easy"))
        #expect(none.runTargetMinutes == nil)
        #expect(none.runTargetKm == nil)
        #expect(try runDay(SharedProgramRun(type: "easy", kilometers: .nan)).runTargetKm == nil)
        #expect(try runDay(SharedProgramRun(type: "easy", kilometers: .infinity)).runTargetKm == nil)
    }

    @Test("guided intervals come back within their bounds and without a goal; a run of another type has no blocks")
    func guidedIntervals() throws {
        let wild = IntervalWorkout(warmupMinutes: 90, repetitions: 0, effort: .meters(10), recoverySeconds: 5_000, cooldownMinutes: -5)
        let guided = try runDay(SharedProgramRun(type: "intervals", minutes: 30, intervals: wild))
        #expect(guided.runIntervals == IntervalWorkout(warmupMinutes: 30, repetitions: 1, effort: .meters(50), recoverySeconds: 600,
                                                       cooldownMinutes: 0))
        #expect(guided.runTargetMinutes == nil)
        #expect(guided.runTargetKm == nil)
        let easy = try runDay(SharedProgramRun(type: "easy", minutes: 30, intervals: .standard))
        #expect(easy.runIntervals == nil)
        #expect(easy.runTargetMinutes == 30)
        let free = try runDay(SharedProgramRun(type: "intervals", minutes: 30))
        #expect(free.runIntervals == nil)
        #expect(free.runTargetMinutes == 30)
        #expect(free.runType == .intervals)
    }

    // MARK: - Custom exercises

    @Test("only the custom exercises a kept row uses are carried, in the order of the link")
    func onlyTheCustomExercisesInUseAreCarried() throws {
        let rows = [
            SharedProgramExercise(reference: .custom(3), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90),
            SharedProgramExercise(reference: .custom(1), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90),
            SharedProgramExercise(reference: .custom(3), sets: 2, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90),
            SharedProgramExercise(reference: .custom(2), sets: 2, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90)
        ]
        let received = try received(rows, customExercises: [custom("Jamais"), custom("Un"), nil, custom("Trois")])
        #expect(received.customExercises.map(\.name) == ["Un", "Trois"])
        #expect(received.droppedExercises == 1)
        let ids = received.program.days[0].exercises.map(\.exercise.userID)
        #expect(ids == [received.customExercises[1].id, received.customExercises[0].id, received.customExercises[1].id])
    }

    @Test("a custom exercise comes with an increment and a rest the app allows")
    func theSettingsOfACustomExerciseAreRepaired() throws {
        func one(_ exercise: SharedCustomExercise) throws -> UserExercise {
            let row = SharedProgramExercise(reference: .custom(0), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90)
            return try #require(try received([row], customExercises: [exercise]).customExercises.first)
        }
        #expect(try one(custom(increment: 0)).defaultIncrementKg == 0.25)
        #expect(try one(custom(increment: -4)).defaultIncrementKg == 0.25)
        #expect(try one(custom(increment: 50)).defaultIncrementKg == 20)
        #expect(try one(custom(increment: nil)).defaultIncrementKg == 2.5)
        #expect(try one(custom(increment: .nan)).defaultIncrementKg == 2.5)
        #expect(try one(custom(increment: 2.26796)).defaultIncrementKg == 2.26796)
        #expect(try one(custom(rest: nil)).defaultRestSeconds == 90)
        #expect(try one(custom(rest: 1_000)).defaultRestSeconds == 300)
        #expect(try one(custom(rest: -5)).defaultRestSeconds == 0)
        #expect(try one(custom(rest: 50)).defaultRestSeconds == 45)
    }

    @Test("a custom exercise keeps what the sender said of it")
    func aCustomExerciseKeepsItsFields() throws {
        let sent = SharedCustomExercise(name: "Gainage", primaryMuscle: .abs, secondaryMuscles: [.hipFlexors, .abs, .obliques, .obliques],
                                        equipment: .bodyweight, pattern: .coreStability, region: .core, loadKind: .bodyweight,
                                        isUnilateral: true, isCompound: true, tracksDuration: true, incrementKg: 1, restSeconds: 45)
        let row = SharedProgramExercise(reference: .custom(0), sets: 3, repsMin: 30, repsMax: 60, targetRPE: 7, restSeconds: 30)
        let exercise = try #require(try received([row], customExercises: [sent]).customExercises.first)
        #expect(exercise.name == "Gainage")
        #expect(exercise.primaryMuscle == .abs)
        #expect(exercise.secondaryMuscles == [.obliques, .hipFlexors])
        #expect(exercise.equipment == .bodyweight)
        #expect(exercise.pattern == .coreStability)
        #expect(exercise.region == .core)
        #expect(exercise.loadKind == .bodyweight)
        #expect(exercise.isUnilateral)
        #expect(exercise.isCompound)
        #expect(exercise.tracksDuration)
        #expect(exercise.defaultIncrementKg == 1)
        #expect(exercise.defaultRestSeconds == 45)
        #expect(!exercise.isArchived)
    }

    @Test("a custom exercise whose name shows nothing is dropped like one this version cannot represent")
    func aCustomExerciseWithoutAVisibleName() throws {
        let row = SharedProgramExercise(reference: .custom(0), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90)
        let received = try received([row, self.row()], customExercises: [custom(" \n ")])
        #expect(received.customExercises.isEmpty)
        #expect(received.droppedExercises == 1)
    }
}
