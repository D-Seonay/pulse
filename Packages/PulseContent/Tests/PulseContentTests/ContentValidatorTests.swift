import Foundation
import PulseContent
import PulseDomain
import Testing

private let countRules: Set<ContentRule> = [.exerciseCount, .patternPopulation]

private func rules(_ library: ContentLibrary, ignoring: Set<ContentRule> = countRules) -> [ContentRule] {
    ContentValidator.issues(in: library, ignoring: ignoring).map(\.rule)
}

@Test func validMinimalLibraryHasNoIssuesExceptCount() {
    let lib = Fixtures.library(exercises: Fixtures.fourExercises(pattern: .squat))
    #expect(ContentValidator.issues(in: lib, ignoring: countRules).isEmpty)
    #expect(rules(lib, ignoring: []).contains(.exerciseCount))
    #expect(!rules(lib, ignoring: []).contains(.patternPopulation))
}

@Test(arguments: ["Bench", "bench_press", "-bench", "bench-", "bench--press", "bénch"])
func rejectsMalformedIDs(id: String) {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises.append(Fixtures.exercise(id: id, alternatives: ["p-1", "p-2", "p-3"]))
    #expect(rules(Fixtures.library(exercises: exercises)) == [.idFormat])
}

@Test func rejectsDuplicateIDs() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises.append(Fixtures.exercise(id: "p-1", alternatives: ["p-2", "p-3", "p-4"]))
    #expect(rules(Fixtures.library(exercises: exercises)) == [.duplicateID])
}

@Test func rejectsMissingNames() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0].name.en = ""
    exercises[1].name.fr = " "
    #expect(rules(Fixtures.library(exercises: exercises)) == [.nameMissing, .nameMissing])
}

@Test func rejectsMuscleListsOutOfBounds() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0].primaryMuscles = []
    exercises[1].primaryMuscles = [.quads, .quads]
    exercises[2].secondaryMuscles = [.quads]      // overlaps the primary
    exercises[3].secondaryMuscles = [.glutes, .hamstrings, .calves, .abs, .obliques]
    #expect(rules(Fixtures.library(exercises: exercises)) == [.primaryMuscles, .primaryMuscles, .secondaryMuscles, .secondaryMuscles])
}

@Test func rejectsAlternativesOfAnotherPatternOrSelfOrUnknown() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises.append(Fixtures.exercise(id: "other", pattern: .hinge, alternatives: ["p-1", "p-2", "p-3"]))
    exercises[0].alternatives = ["p-1", "p-2", "p-3"]           // cites itself
    exercises[1].alternatives = ["ghost", "p-3", "p-4"]         // unknown
    exercises[2].alternatives = ["p-1", "p-2"]                  // not 3
    exercises[3].alternatives = ["p-1", "p-1", "p-2"]           // duplicate
    #expect(rules(Fixtures.library(exercises: exercises)).filter { $0 == .alternatives }.count == 5)
}

@Test func rejectsWrongCueOrMistakeCounts() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0] = Fixtures.exercise(id: "p-1", alternatives: ["p-2", "p-3", "p-4"], cues: 2)
    exercises[1] = Fixtures.exercise(id: "p-2", alternatives: ["p-1", "p-3", "p-4"], mistakes: 4)
    exercises[2].cues.fr[0] = String(repeating: "x", count: 91)
    #expect(rules(Fixtures.library(exercises: exercises)) == [.cues, .mistakes, .cues])
}

@Test func rejectsIncrementAndRestOutsideAllowedValues() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0] = Fixtures.exercise(id: "p-1", alternatives: ["p-2", "p-3", "p-4"], increment: 3)
    exercises[1] = Fixtures.exercise(id: "p-2", alternatives: ["p-1", "p-3", "p-4"], rest: 75)
    #expect(rules(Fixtures.library(exercises: exercises)) == [.increment, .rest])
}

@Test func rejectsUnpopulatedPattern() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[3].retired = true
    #expect(rules(Fixtures.library(exercises: exercises), ignoring: [.exerciseCount, .alternatives]) == [.patternPopulation])
}

@Test func rejectsTemplateReferencingRetiredOrUnknownExercise() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0].retired = true
    let day = Fixtures.strengthDay(id: "a", exercises: [Fixtures.templateExercise("p-1"), Fixtures.templateExercise("ghost")])
    let template = Fixtures.template(days: [day], suggestedWeek: ["a", nil, nil, nil, nil, nil, nil], sessionsPerWeek: 1)
    let lib = Fixtures.library(exercises: exercises, templates: [template])
    #expect(rules(lib, ignoring: [.exerciseCount, .patternPopulation, .alternatives]) == [.templateExercise, .templateExercise])
}

@Test func rejectsTemplateParameterRanges() {
    let day = Fixtures.strengthDay(id: "a", exercises: [
        Fixtures.templateExercise("p-1", sets: 7), Fixtures.templateExercise("p-2", repsMin: 12, repsMax: 8),
        Fixtures.templateExercise("p-3", rpe: 7.25), Fixtures.templateExercise("p-4", rest: 100)
    ])
    let template = Fixtures.template(days: [day], suggestedWeek: ["a", nil, nil, nil, nil, nil, nil], sessionsPerWeek: 1)
    let lib = Fixtures.library(exercises: Fixtures.fourExercises(pattern: .squat), templates: [template])
    #expect(rules(lib) == [.templateSets, .templateReps, .templateRPE, .templateRest])
}

@Test func acceptsSupersetsOfTwoToFiveConsecutiveExercises() {
    let three = Fixtures.strengthDay(id: "a", exercises: [
        Fixtures.templateExercise("p-1", superset: 1), Fixtures.templateExercise("p-2", superset: 1),
        Fixtures.templateExercise("p-3", superset: 1)
    ])
    let pairs = Fixtures.strengthDay(id: "b", exercises: [
        Fixtures.templateExercise("p-1", superset: 1), Fixtures.templateExercise("p-2", superset: 1),
        Fixtures.templateExercise("p-3", superset: 2), Fixtures.templateExercise("p-4", superset: 2)
    ])
    let template = Fixtures.template(days: [three, pairs], suggestedWeek: ["a", "b", nil, nil, nil, nil, nil], sessionsPerWeek: 2)
    let lib = Fixtures.library(exercises: Fixtures.fourExercises(pattern: .squat), templates: [template])
    #expect(rules(lib).isEmpty)
}

@Test func rejectsSupersetOfOneSixOrNonConsecutive() {
    let single = Fixtures.strengthDay(id: "a", exercises: [
        Fixtures.templateExercise("p-1", superset: 1), Fixtures.templateExercise("p-2")
    ])
    let split = Fixtures.strengthDay(id: "b", exercises: [
        Fixtures.templateExercise("p-1", superset: 1), Fixtures.templateExercise("p-2"), Fixtures.templateExercise("p-3", superset: 1)
    ])
    let six = Fixtures.strengthDay(id: "c", exercises: ["p-1", "p-2", "p-3", "p-4", "q-1", "q-2"].map {
        Fixtures.templateExercise($0, superset: 1)
    })
    let template = Fixtures.template(days: [single, split, six], suggestedWeek: ["a", "b", "c", nil, nil, nil, nil],
                                     sessionsPerWeek: 3)
    let exercises = Fixtures.fourExercises(pattern: .squat) + Fixtures.fourExercises(pattern: .squat, prefix: "q")
    let lib = Fixtures.library(exercises: exercises, templates: [template])
    #expect(rules(lib) == [.superset, .superset, .superset])
}

@Test func rejectsRunDayWithBothTargetsOrStrengthDayWithoutExercises() {
    let both = TemplateDay(id: "r", name: LocalizedText(fr: "Course"), kind: .run,
                           run: RunTarget(type: .easy, targetMinutes: 40, targetKm: 8))
    let none = TemplateDay(id: "n", name: LocalizedText(fr: "Course"), kind: .run)
    let empty = Fixtures.strengthDay(id: "e", exercises: [])
    let template = Fixtures.template(days: [both, none, empty], suggestedWeek: ["r", "n", "e", nil, nil, nil, nil], sessionsPerWeek: 3)
    let lib = Fixtures.library(exercises: Fixtures.fourExercises(pattern: .squat), templates: [template])
    #expect(rules(lib) == [.runTarget, .runTarget, .runTarget])
}

@Test func rejectsSuggestedWeekMismatch() {
    let day = Fixtures.strengthDay(id: "a", exercises: [Fixtures.templateExercise("p-1")])
    let short = Fixtures.template(id: "s", days: [day], suggestedWeek: ["a", nil, nil, nil, nil, nil], sessionsPerWeek: 1)
    let unknown = Fixtures.template(id: "u", days: [day], suggestedWeek: ["zz", nil, nil, nil, nil, nil, nil], sessionsPerWeek: 1)
    let count = Fixtures.template(id: "c", days: [day], suggestedWeek: ["a", "a", nil, nil, nil, nil, nil], sessionsPerWeek: 1)
    let missing = Fixtures.template(id: "m", days: [day], suggestedWeek: [nil, nil, nil, nil, nil, nil, nil], sessionsPerWeek: 0)
    let lib = Fixtures.library(exercises: Fixtures.fourExercises(pattern: .squat), templates: [short, unknown, count, missing])
    #expect(rules(lib) == [.suggestedWeek, .suggestedWeek, .sessionsPerWeek, .suggestedWeek])
}

@Test func rejectsDuplicateDayIDs() {
    let day = Fixtures.strengthDay(id: "a", exercises: [Fixtures.templateExercise("p-1")])
    let template = Fixtures.template(days: [day, day], suggestedWeek: ["a", nil, nil, nil, nil, nil, nil], sessionsPerWeek: 1)
    let lib = Fixtures.library(exercises: Fixtures.fourExercises(pattern: .squat), templates: [template])
    #expect(rules(lib) == [.dayID])
}

@Test func rejectsDuplicateExerciseInDay() {
    let day = Fixtures.strengthDay(id: "a", exercises: [Fixtures.templateExercise("p-1"), Fixtures.templateExercise("p-2"),
                                                        Fixtures.templateExercise("p-1")])
    let template = Fixtures.template(days: [day], suggestedWeek: ["a", nil, nil, nil, nil, nil, nil], sessionsPerWeek: 1)
    let lib = Fixtures.library(exercises: Fixtures.fourExercises(pattern: .squat), templates: [template])
    #expect(rules(lib) == [.duplicateExerciseInDay])
}

@Test func rejectsDuplicateRiskArea() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0].riskAreas = [.knees, .knees]
    exercises[1].riskAreas = [.knees, .wrists]
    #expect(rules(Fixtures.library(exercises: exercises)) == [.riskAreas])
}

@Test func durationTargetsAreSecondsFromTenToThreeHundred() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0] = Fixtures.exercise(id: "p-1", alternatives: ["p-2", "p-3", "p-4"], tracksDuration: true)
    let accepted = Fixtures.strengthDay(id: "a", exercises: [Fixtures.templateExercise("p-1", repsMin: 45, repsMax: 60)])
    let tooShort = Fixtures.strengthDay(id: "b", exercises: [Fixtures.templateExercise("p-1", repsMin: 5, repsMax: 10)])
    let tooLong = Fixtures.strengthDay(id: "c", exercises: [Fixtures.templateExercise("p-1", repsMin: 60, repsMax: 301)])
    let repsStillCapped = Fixtures.strengthDay(id: "d", exercises: [Fixtures.templateExercise("p-2", repsMin: 45, repsMax: 60)])
    let template = Fixtures.template(days: [accepted, tooShort, tooLong, repsStillCapped],
                                     suggestedWeek: ["a", "b", "c", "d", nil, nil, nil], sessionsPerWeek: 4)
    let issues = ContentValidator.issues(in: Fixtures.library(exercises: exercises, templates: [template]), ignoring: [.exerciseCount])
    #expect(issues.map(\.subject) == ["t/b/p-1", "t/c/p-1", "t/d/p-2"])
    #expect(issues.allSatisfy { $0.rule == .templateReps })
}

@Test func acceptsWellFormedVariants() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0].variants = [
        ExerciseVariant(name: LocalizedText(fr: "Barre haute", en: "High bar"),
                        effect: LocalizedText(fr: "Plus de quadriceps.", en: "More quads."), emphasis: [.quads]),
        ExerciseVariant(name: LocalizedText(fr: "Barre basse", en: "Low bar"),
                        effect: LocalizedText(fr: "Plus de fessiers.", en: "More glutes."))
    ]
    #expect(rules(Fixtures.library(exercises: exercises)).isEmpty)
}

@Test func rejectsMalformedVariants() {
    let good = ExerciseVariant(name: LocalizedText(fr: "Barre haute", en: "High bar"),
                               effect: LocalizedText(fr: "Plus de quadriceps.", en: "More quads."))
    var missingEnglish = good
    missingEnglish.effect.en = nil
    var longName = good
    longName.name.fr = String(repeating: "a", count: 41)
    var doubledMuscle = good
    doubledMuscle.emphasis = [.quads, .quads]
    for variants in [[missingEnglish], [longName], [doubledMuscle], [good, good], Array(repeating: good, count: 5)] {
        var exercises = Fixtures.fourExercises(pattern: .squat)
        exercises[0].variants = variants
        #expect(rules(Fixtures.library(exercises: exercises)).contains(.variants))
    }
}

// MARK: - Mixed days

/// A cardio group whose first member is the run exercise (bodyweight), and four external squat stations.
private func mixedExercises() -> [Exercise] {
    let cardio = [MixedCircuit.runExerciseID, "c-1", "c-2", "c-3"]
    let runners = cardio.map { id in
        Fixtures.exercise(id: id, pattern: .cardio, alternatives: cardio.filter { $0 != id }, tracksDuration: true,
                          loadKind: .bodyweight)
    }
    return runners + Fixtures.fourExercises(pattern: .squat)
}

private func mixedTemplate(_ circuit: MixedCircuit, placed: Bool = false, extraDays: [TemplateDay] = []) -> ProgramTemplate {
    let day = TemplateDay(id: "m", name: LocalizedText(fr: "Mixte"), kind: .strength, mixedCircuit: circuit)
    let others = extraDays.map(\.id)
    let week: [String?] = placed ? ["m"] + others : others
    let padded = (week + Array(repeating: nil, count: 7)).prefix(7)
    return Fixtures.template(days: [day] + extraDays, suggestedWeek: Array(padded), sessionsPerWeek: week.count)
}

private func mixedIssues(_ circuit: MixedCircuit, placed: Bool = false) -> [ContentRule] {
    rules(Fixtures.library(exercises: mixedExercises(), templates: [mixedTemplate(circuit, placed: placed)]))
}

private let runStep = MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1000))
private let stationStep = MixedStep(exerciseID: "p-1", target: .reps(50))

@Test func acceptsAnUnplacedMixedDay() {
    #expect(mixedIssues(MixedCircuit(rounds: 1, steps: [runStep, stationStep])).isEmpty)
    #expect(mixedIssues(MixedCircuit(rounds: 8, steps: [runStep, stationStep]), placed: true).isEmpty)
}

@Test func stillRejectsAnUnplacedStrengthDay() {
    let day = Fixtures.strengthDay(id: "a", exercises: [Fixtures.templateExercise("p-1")])
    let mixed = TemplateDay(id: "m", name: LocalizedText(fr: "Mixte"), kind: .strength,
                            mixedCircuit: MixedCircuit(rounds: 1, steps: [runStep, stationStep]))
    let template = Fixtures.template(days: [day, mixed], suggestedWeek: [nil, nil, nil, nil, nil, nil, nil], sessionsPerWeek: 0)
    let lib = Fixtures.library(exercises: mixedExercises(), templates: [template])
    #expect(rules(lib) == [.suggestedWeek])
}

@Test func rejectsAMixedDayWithoutRunStepOrWithoutStation() {
    #expect(mixedIssues(MixedCircuit(rounds: 1, steps: [stationStep, stationStep])) == [.mixedCircuit])
    #expect(mixedIssues(MixedCircuit(rounds: 1, steps: [runStep, runStep])) == [.mixedCircuit])
}

@Test func rejectsALoadOnABodyweightExercise() {
    let loadedStation = MixedStep(exerciseID: "p-1", target: .reps(50), loadKg: 20)
    let loadedRun = MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1000), loadKg: 10)
    #expect(mixedIssues(MixedCircuit(rounds: 1, steps: [runStep, loadedStation])).isEmpty)
    #expect(mixedIssues(MixedCircuit(rounds: 1, steps: [loadedRun, stationStep])) == [.mixedCircuit])
}

@Test func rejectsMixedRoundsAndStepCountsOutOfRange() {
    #expect(mixedIssues(MixedCircuit(rounds: 0, steps: [runStep, stationStep])) == [.mixedCircuit])
    #expect(mixedIssues(MixedCircuit(rounds: 9, steps: [runStep, stationStep])) == [.mixedCircuit])
    #expect(mixedIssues(MixedCircuit(rounds: 1, steps: [runStep])) == [.mixedCircuit, .mixedCircuit])
    let tooMany = Array(repeating: [runStep, stationStep], count: 9).flatMap { $0 }
    #expect(mixedIssues(MixedCircuit(rounds: 1, steps: tooMany)) == [.mixedCircuit])
}

@Test func rejectsMixedTargetsOutOfRange() {
    func issues(_ target: MixedTarget) -> [ContentRule] {
        mixedIssues(MixedCircuit(rounds: 1, steps: [runStep, MixedStep(exerciseID: "p-1", target: target)]))
    }
    #expect(issues(.meters(10)).isEmpty && issues(.meters(5000)).isEmpty)
    #expect(issues(.reps(1)).isEmpty && issues(.reps(150)).isEmpty)
    #expect(issues(.seconds(10)).isEmpty && issues(.seconds(1800)).isEmpty)
    #expect(issues(.meters(9)) == [.mixedCircuit] && issues(.meters(5001)) == [.mixedCircuit])
    #expect(issues(.reps(0)) == [.mixedCircuit] && issues(.reps(151)) == [.mixedCircuit])
    #expect(issues(.seconds(9)) == [.mixedCircuit] && issues(.seconds(1801)) == [.mixedCircuit])
}

@Test func rejectsAMixedStepOnAnUnknownExercise() {
    let unknown = MixedStep(exerciseID: "nope", target: .reps(10))
    #expect(mixedIssues(MixedCircuit(rounds: 1, steps: [runStep, stationStep, unknown])) == [.mixedCircuit])
}

@Test func rejectsAMixedDayWithExercisesOrARun() {
    let circuit = MixedCircuit(rounds: 1, steps: [runStep, stationStep])
    let withExercise = TemplateDay(id: "e", name: LocalizedText(fr: "E"), kind: .strength,
                                   exercises: [Fixtures.templateExercise("p-1")], mixedCircuit: circuit)
    let withRun = TemplateDay(id: "r", name: LocalizedText(fr: "R"), kind: .strength,
                              run: RunTarget(type: .easy, targetMinutes: 30), mixedCircuit: circuit)
    let runKind = TemplateDay(id: "k", name: LocalizedText(fr: "K"), kind: .run,
                              run: RunTarget(type: .easy, targetMinutes: 30), mixedCircuit: circuit)
    let template = Fixtures.template(days: [withExercise, withRun, runKind], suggestedWeek: ["e", "r", "k", nil, nil, nil, nil],
                                     sessionsPerWeek: 3)
    let lib = Fixtures.library(exercises: mixedExercises(), templates: [template])
    #expect(rules(lib) == [.mixedCircuit, .mixedCircuit, .mixedCircuit])
}
