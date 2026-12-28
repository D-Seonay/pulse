import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing

struct ProgramAdopterTests {
    private let library = ContentLibrary.bundled
    private let now = TestClock.date("2026-11-02T08:00")
    private var adopter: ProgramAdopter { ProgramAdopter(library: library) }

    private func template(_ id: String) throws -> ProgramTemplate {
        try #require(library.programTemplate(id: id))
    }

    private func contentIDs(_ day: RoutineDay) -> [String] {
        day.exercises.compactMap { $0.exercise.contentID }
    }

    @Test func fullGymWithoutConstraintsCopiesTheTemplate() throws {
        let ppl = try template("ppl-3")
        let reference = Program(template: ppl, now: now)
        let program = adopter.adopt(ppl, equipment: .fullGym, painAreas: [], restWeekdays: [], now: now)
        #expect(program.days.map(contentIDs) == reference.days.map(contentIDs))
        #expect(program.templateID == "ppl-3")
        #expect(program.sessionsPerWeek == 3)
        let placed = program.weekLayout.map { id in id.flatMap { id in program.days.first { $0.id == id }?.name } }
        let expected = reference.weekLayout.map { id in id.flatMap { id in reference.days.first { $0.id == id }?.name } }
        #expect(placed == expected)
        #expect(program.weekLayout.map { $0 != nil } == [true, false, true, false, true, false, false])
    }

    @Test func homeGymReplacesMachinesWithoutDuplicates() throws {
        let program = adopter.adopt(try template("ppl-3"), equipment: .homeGym, painAreas: [], restWeekdays: [], now: now)
        let push = try #require(program.days.first)
        #expect(contentIDs(push) == ["bench-press-dumbbell", "incline-bench-press-dumbbell", "dumbbell-fly", "dips",
                                     "seated-wrist-curl-dumbbell", "reverse-crunch"])
        for day in program.days {
            let ids = contentIDs(day)
            #expect(Set(ids).count == ids.count)
        }
    }

    @Test func replacementsKeepTheSetsAndRepsOfTheTemplate() throws {
        let ppl = try template("ppl-3")
        let program = adopter.adopt(ppl, equipment: .homeGym, painAreas: [], restWeekdays: [], now: now)
        let pushTemplate = try #require(ppl.days.first)
        let push = try #require(program.days.first)
        #expect(push.exercises.map(\.sets) == pushTemplate.exercises.map(\.sets))
        #expect(push.exercises.map(\.repsMax) == pushTemplate.exercises.map(\.repsMax))
        #expect(push.exercises.map(\.order) == Array(0..<pushTemplate.exercises.count))
    }

    @Test func restDaysSlideTheAdoptedWeek() throws {
        let program = adopter.adopt(try template("ppl-3"), equipment: .fullGym, painAreas: [], restWeekdays: [.monday], now: now)
        #expect(program.weekLayout.map { $0 != nil } == [false, true, true, false, true, false, false])
        #expect(program.sessionsPerWeek == 3)
    }

    @Test func sessionsPerWeekCountsThePlacedDays() throws {
        let program = adopter.adopt(try template("ppl-6"), equipment: .fullGym, painAreas: [],
                                    restWeekdays: [.saturday, .sunday], now: now)
        #expect(program.weekLayout.compactMap { $0 }.count == 5)
        #expect(program.sessionsPerWeek == 5)
    }

    @Test func shoulderPainReplacesDips() {
        #expect(adopter.substitute("dips", equipment: .fullGym, painAreas: [.shoulders], excluding: []) == "close-grip-bench-press")
    }

    @Test func noAcceptableAlternativeKeepsOriginal() {
        let result = adopter.substitute("overhead-press-barbell", equipment: .fullGym, painAreas: [.shoulders], excluding: [])
        #expect(result == "overhead-press-barbell")
    }

    @Test func usedExercisesAreSkipped() {
        let result = adopter.substitute("chest-press-machine", equipment: .homeGym, painAreas: [], excluding: ["bench-press-dumbbell"])
        #expect(result == "incline-bench-press-dumbbell")
    }

    @Test func allowedExerciseWithoutRiskIsKept() {
        let result = adopter.substitute("bench-press-barbell", equipment: .fullGym, painAreas: [.wrists], excluding: [])
        #expect(result == "bench-press-barbell")
    }

    @Test func unknownExerciseIsKept() {
        #expect(adopter.substitute("nope", equipment: .homeGym, painAreas: [.knees], excluding: []) == "nope")
    }
}

/// A held exercise is counted in seconds: a replacement not counted the same way takes the range of an added exercise.
extension ProgramAdopterTests {
    @Test func aBodyweightHyroxKeepsValidRanges() throws {
        let directory = ExerciseDirectory(library: library, userExercises: [])
        let program = adopter.adopt(try template("hyrox"), equipment: .bodyweight, painAreas: [], restWeekdays: [], now: now)
        for exercise in program.days.flatMap(\.exercises) {
            let timed = directory.info(exercise.exercise)?.tracksDuration ?? false
            #expect(RoutineRules.issues(in: exercise, tracksDuration: timed).isEmpty,
                    Comment(rawValue: exercise.exercise.contentID ?? ""))
        }
        // Functional strength, easy run, stations, long outing, run + stations and the simulation (mixed days).
        try #require(program.days.count == 6)
        // The farmer's carry of functional strength (3 × 40–60 s) becomes burpees: 8 to 12 reps.
        let burpees = try #require(program.days[0].exercises.first { $0.exercise.contentID == "burpee-broad-jump" })
        #expect(burpees.sets == 3 && burpees.repsMin == 8 && burpees.repsMax == 12)
        // Without a machine the SkiErg becomes running, the only bodyweight cardio exercise; both are timed: it keeps its seconds.
        let running = try #require(program.days[2].exercises.first { $0.exercise.contentID == "running" })
        #expect(running.repsMin == 60 && running.repsMax == 60)
    }

    @Test func repsReplacedByATimedExerciseStartFromTheAddedSeconds() throws {
        // The adductor machine (12–15 reps) becomes a held Copenhagen plank: 30 to 60 s.
        let program = adopter.adopt(try template("ppl-3"), equipment: .homeGym, painAreas: [], restWeekdays: [], now: now)
        let legs = try #require(program.days.first { contentIDs($0).contains("copenhagen-plank") })
        let plank = try #require(legs.exercises.first { $0.exercise.contentID == "copenhagen-plank" })
        #expect(plank.repsMin == 30 && plank.repsMax == 60)
    }
}

/// A mixed day keeps its circuit as is; its exercises are only the fallback for older app versions.
extension ProgramAdopterTests {
    @Test func adoptedMixedDayCarriesFallbackStations() throws {
        let hyrox = try template("hyrox")
        let program = adopter.adopt(hyrox, equipment: .fullGym, painAreas: [], restWeekdays: [], now: now)
        let index = try #require(hyrox.days.firstIndex { $0.id == "course-stations" })
        let day = program.days[index]
        #expect(contentIDs(day) == ["ski-erg", "sled-push", "rowing-machine", "wall-ball"])
        #expect(day.exercises.allSatisfy { $0.sets == 1 && $0.targetRPE == 8 && $0.restSeconds == 60 && $0.supersetGroup == nil })
        let wallBall = try #require(day.exercises.last)
        #expect(wallBall.repsMin == 30 && wallBall.repsMax == 30)
        #expect(day.exercises.dropLast().allSatisfy { $0.repsMin == 60 && $0.repsMax == 60 })
    }

    @Test func circuitIsNeverSubstituted() throws {
        let hyrox = try template("hyrox")
        let program = adopter.adopt(hyrox, equipment: .bodyweight, painAreas: [], restWeekdays: [], now: now)
        let templateCircuits = hyrox.days.compactMap(\.mixedCircuit)
        #expect(!templateCircuits.isEmpty)
        #expect(program.days.compactMap(\.mixedCircuit) == templateCircuits)
    }
}
