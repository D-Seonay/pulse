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

/// Un exercice tenu se compte en secondes : un remplaçant qui ne se compte pas pareil reprend la fourchette d'un exercice ajouté.
extension ProgramAdopterTests {
    @Test func aBodyweightHyroxKeepsValidRanges() throws {
        let directory = ExerciseDirectory(library: library, userExercises: [])
        let program = adopter.adopt(try template("hyrox"), equipment: .bodyweight, painAreas: [], restWeekdays: [], now: now)
        for exercise in program.days.flatMap(\.exercises) {
            let timed = directory.info(exercise.exercise)?.tracksDuration ?? false
            #expect(RoutineRules.issues(in: exercise, tracksDuration: timed).isEmpty,
                    Comment(rawValue: exercise.exercise.contentID ?? ""))
        }
        // Force fonctionnelle, course facile, stations, fractionné, sortie longue.
        try #require(program.days.count == 5)
        // Le farmer's carry de la force fonctionnelle (3 × 40–60 s) devient des burpees : 8 à 12 répétitions.
        let burpees = try #require(program.days[0].exercises.first { $0.exercise.contentID == "burpee-broad-jump" })
        #expect(burpees.sets == 3 && burpees.repsMin == 8 && burpees.repsMax == 12)
        // Les stations gardent leurs secondes.
        let skiErg = try #require(program.days[2].exercises.first { $0.exercise.contentID == "ski-erg" })
        #expect(skiErg.repsMin == 60 && skiErg.repsMax == 60)
    }

    @Test func repsReplacedByATimedExerciseStartFromTheAddedSeconds() throws {
        // L'adducteur à la machine (12–15 répétitions) devient un gainage copenhague, tenu : 30 à 60 s.
        let program = adopter.adopt(try template("ppl-3"), equipment: .homeGym, painAreas: [], restWeekdays: [], now: now)
        let legs = try #require(program.days.first { contentIDs($0).contains("copenhagen-plank") })
        let plank = try #require(legs.exercises.first { $0.exercise.contentID == "copenhagen-plank" })
        #expect(plank.repsMin == 30 && plank.repsMax == 60)
    }
}
