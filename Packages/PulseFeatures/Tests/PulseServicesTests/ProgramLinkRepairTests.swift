import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

@Suite("Shared program links: numbers, ranges per set and supersets are repaired")
struct ProgramLinkRepairTests: ReceivedLinkTesting {
    // MARK: - Numbers

    @Test("sets come back between 1 and 10")
    func setsAreClamped() throws {
        let sets = try exercises([row(sets: 0), row(sets: 99), row(sets: -largest), row(sets: largest), row(sets: 1), row(sets: 10)])
        #expect(sets.map(\.sets) == [1, 10, 1, 10, 1, 10])
    }

    @Test("a range comes back in order and between 1 and 30 reps")
    func repsAreOrderedAndClamped() throws {
        let rows = try exercises([row(sets: 3, 40, 3), row(sets: 3, 0, 0), row(sets: 3, -largest, largest), row(sets: 3, 12, 8)])
        #expect(rows.map(\.repsMin) == [3, 1, 1, 8])
        #expect(rows.map(\.repsMax) == [30, 1, 30, 12])
    }

    @Test("an exercise counted in time comes back between 5 and 5,400 seconds, from the catalog or from the link")
    func secondsAreOrderedAndClamped() throws {
        let rows = try exercises(
            [row("plank", 2, 9_000), row("plank", 600, 30),
             SharedProgramExercise(reference: .custom(0), sets: 3, repsMin: 1, repsMax: 90, targetRPE: 8, restSeconds: 60),
             SharedProgramExercise(reference: .custom(1), sets: 3, repsMin: 1, repsMax: 90, targetRPE: 8, restSeconds: 60)],
            customExercises: [custom("Chaise", timed: true), custom("Tirage", timed: false)])
        #expect(rows.map(\.repsMin) == [5, 30, 5, 1])
        #expect(rows.map(\.repsMax) == [5_400, 600, 90, 30])
    }

    @Test("an effort level comes back between 6 and 10, on a half point; one that is not a number becomes 8")
    func theEffortIsRoundedAndClamped() throws {
        let written: [Double] = [3, 7.3, 12, 8.75, 6.2, -1e300, 1e300, 9.5, .infinity, -.infinity, .nan]
        let rows = try exercises(written.map { row(rpe: $0) })
        #expect(rows.map(\.targetRPE) == [6, 7.5, 10, 9, 6, 6, 10, 9.5, 10, 6, 8])
    }

    @Test("a rest comes back between 0 and 300 seconds, on a quarter of a minute")
    func theRestIsRoundedAndClamped() throws {
        let rows = try exercises([row(rest: 7), row(rest: 100), row(rest: 900), row(rest: -30), row(rest: largest), row(rest: 8),
                                  row(rest: 135)])
        #expect(rows.map(\.restSeconds) == [0, 105, 300, 0, 300, 15, 135])
    }

    @Test("the largest numbers a link can hold never trap, in any place")
    func theLargestNumbersNeverTrap() throws {
        for value in [largest, -largest] {
            let targets = Array(repeating: SetTarget(repsMin: value, repsMax: -value), count: 10)
            let rows = try exercises(
                [row(sets: value, value, -value, rpe: Double(value), rest: value, group: value, targets: targets),
                 row("plank", sets: -value, -value, value, rpe: -Double(value), rest: -value, group: value, targets: targets),
                 SharedProgramExercise(reference: .custom(value), sets: 3, repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90)],
                customExercises: [custom(increment: Double(value), rest: value)])
            #expect(rows.count == 2)
            #expect(RoutineRules.issues(in: rows[0], tracksDuration: false).isEmpty)
            #expect(RoutineRules.issues(in: rows[1], tracksDuration: true).isEmpty)
            let run = try runDay(SharedProgramRun(type: "intervals", minutes: value, kilometers: Double(value), intervals: IntervalWorkout(
                warmupMinutes: value, repetitions: value, effort: .meters(value), recoverySeconds: value, cooldownMinutes: value)))
            #expect(run.runIntervals == run.runIntervals?.clamped)
        }
    }

    // MARK: - Ranges per set

    @Test("ranges per set are kept when there is one per set: each in order, within the bounds, and the exercise covers them")
    func rangesPerSetAreKept() throws {
        let targets = [SetTarget(repsMin: 12, repsMax: 10), SetTarget(repsMin: 8, repsMax: 40), SetTarget(repsMin: 0, repsMax: 6)]
        let kept = try #require(try exercises([row(sets: 3, 20, 25, targets: targets)]).first)
        #expect(kept.setTargets == [SetTarget(repsMin: 10, repsMax: 12), SetTarget(repsMin: 8, repsMax: 30),
                                    SetTarget(repsMin: 1, repsMax: 6)])
        #expect(kept.repsMin == 1)
        #expect(kept.repsMax == 30)
        #expect(RoutineRules.issues(in: kept, tracksDuration: false).isEmpty)
    }

    @Test("ranges per set that are not one per set are removed, and the range of the exercise stays")
    func rangesPerSetThatDoNotMatchAreRemoved() throws {
        let two = [SetTarget(repsMin: 8, repsMax: 10), SetTarget(repsMin: 6, repsMax: 8)]
        let rows = try exercises([row(sets: 3, 5, 9, targets: two), row(sets: 3, 5, 9, targets: []), row(sets: 1, 5, 9, targets: two)])
        #expect(rows.map(\.setTargets) == [nil, nil, nil])
        #expect(rows.map(\.repsMin) == [5, 5, 5])
        #expect(rows.map(\.repsMax) == [9, 9, 9])
    }

    @Test("ranges per set written for a number of sets the editor refuses are removed with it")
    func rangesPerSetOfSetsOutsideTheBounds() throws {
        let ten = Array(repeating: SetTarget(repsMin: 8, repsMax: 10), count: 10)
        let rows = try exercises([row(sets: 12, 5, 9, targets: ten), row(sets: 0, 5, 9, targets: []), row(sets: 10, 5, 9, targets: ten)])
        #expect(rows.map(\.sets) == [10, 1, 10])
        #expect(rows.map { $0.setTargets?.count } == [nil, nil, 10])
        #expect(rows.map(\.repsMin) == [5, 5, 8])
        #expect(rows.map(\.repsMax) == [9, 9, 10])
    }

    // MARK: - Supersets

    @Test("a superset keeps two to five exercises in a row, numbered from 1", arguments: [
        ([1, 1, nil, 2], [1, 1, nil, nil]),
        ([7, 7, 3, 3], [1, 1, 2, 2]),
        ([4, 4, 4, 4, 4], [1, 1, 1, 1, 1]),
        ([4, 4, 4, 4, 4, 4], [nil, nil, nil, nil, nil, nil]),
        ([1, nil, 1], [nil, nil, nil]),
        ([1, 2, 1, 2], [nil, nil, nil, nil]),
        ([nil, 5, 5, 5, nil, 5, 5], [nil, 1, 1, 1, nil, 2, 2]),
        ([2, 2, 2, 2, 2, 2, 9, 9], [nil, nil, nil, nil, nil, nil, 1, 1]),
        ([0, 0, -3, -3], [1, 1, 2, 2])
    ] as [([Int?], [Int?])])
    func supersetsAreKeptOrDissolved(written: [Int?], expected: [Int?]) throws {
        let rows = try exercises(written.map { row(group: $0) })
        #expect(rows.map(\.supersetGroup) == expected)
        #expect(rows.map(\.order) == Array(rows.indices))
    }

    @Test("a superset that loses an exercise this version does not know keeps the others, or is dissolved when one is left")
    func aSupersetThatLosesAnExercise() throws {
        let pair = try received([row(group: 1), row("exercise-from-a-later-version", group: 1)])
        #expect(pair.program.days[0].exercises.map(\.supersetGroup) == [nil])
        #expect(pair.droppedExercises == 1)
        let trio = try received([row(group: 1), row("exercise-from-a-later-version", group: 1), row("plank", group: 1)])
        #expect(trio.program.days[0].exercises.map(\.supersetGroup) == [1, 1])
        #expect(trio.program.days[0].exercises.map(\.exercise.contentID) == ["push-up", "plank"])
        #expect(trio.program.days[0].exercises.map(\.order) == [0, 1])
        let six = try received(Array(repeating: row(group: 1), count: 5) + [row("exercise-from-a-later-version", group: 1)])
        #expect(six.program.days[0].exercises.map(\.supersetGroup) == [1, 1, 1, 1, 1])
    }
}
