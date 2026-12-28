import PulseContent
import PulseDomain
import Testing

private struct Row: Equatable {
    let day: String
    let exercise: String
    let sets: Int
    let min: Int
    let max: Int
    let rpe: Double
    let rest: Int
    let superset: Int?

    init(_ day: String, _ exercise: String, _ sets: Int, _ min: Int, _ max: Int, _ rpe: Double, _ rest: Int, _ superset: Int? = nil) {
        self.day = day
        self.exercise = exercise
        self.sets = sets
        self.min = min
        self.max = max
        self.rpe = rpe
        self.rest = rest
        self.superset = superset
    }
}

@Test func sixTemplatesInOrderAndValid() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    #expect(lib.programTemplates.map(\.id) == ["ppl-3", "ppl-6", "upper-lower", "full-body", "runner-strength", "hyrox"])
    let issues = ContentValidator.issues(in: lib)
    #expect(issues.isEmpty, Comment(rawValue: issues.map(\.description).joined(separator: "\n")))
}

@Test func ppl3MatchesMatheoRoutineExactly() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let template = try #require(lib.programTemplate(id: "ppl-3"))
    #expect(template.recommendedFor == TemplateRecommendation(focus: .strength, daysPerWeek: [3]))
    #expect(template.sessionsPerWeek == 3)
    #expect(template.suggestedWeek == ["push", nil, "pull", nil, "legs", nil, nil])
    let rows: [Row] = [
        Row("push", "bench-press-barbell", 4, 6, 10, 8, 120), Row("push", "chest-press-machine", 3, 8, 12, 8, 90),
        Row("push", "pec-deck-machine", 3, 10, 15, 8, 60), Row("push", "triceps-pushdown-cable", 3, 10, 15, 8, 60, 1),
        Row("push", "wrist-curl-cable", 3, 12, 20, 8, 60, 1), Row("push", "crunch-machine", 3, 12, 20, 8, 60),
        Row("pull", "lat-pulldown-machine", 4, 8, 12, 8, 90), Row("pull", "seated-row-machine-iso-lateral", 3, 8, 12, 8, 90),
        Row("pull", "lateral-raise-machine", 3, 12, 15, 8, 60), Row("pull", "preacher-curl-machine", 3, 10, 12, 8, 60),
        Row("pull", "hammer-curl-dumbbell", 3, 10, 12, 8, 60),
        Row("legs", "leg-press-machine", 4, 8, 12, 8, 120), Row("legs", "lying-leg-curl-machine", 3, 10, 12, 8, 90),
        Row("legs", "hip-abduction-machine", 3, 12, 15, 8, 60), Row("legs", "hip-adduction-machine", 3, 12, 15, 8, 60),
        Row("legs", "seated-calf-raise-machine", 4, 12, 15, 8, 60), Row("legs", "leg-extension-machine", 3, 12, 15, 8, 60)
    ]
    let flat = template.days.flatMap { day in
        day.exercises.map { Row(day.id, $0.exercise, $0.sets, $0.repsMin, $0.repsMax, $0.targetRPE, $0.restSeconds, $0.supersetGroup) }
    }
    #expect(flat == rows)
}

@Test func otherTemplatesFollowTheirFrames() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let ppl6 = try #require(lib.programTemplate(id: "ppl-6"))
    #expect(ppl6.days.count == 6 && ppl6.sessionsPerWeek == 6 && ppl6.suggestedWeek[6] == nil)
    #expect(ppl6.days.map(\.id) == ["push", "pull", "legs", "push-2", "pull-2", "legs-2"])
    let upperLower = try #require(lib.programTemplate(id: "upper-lower"))
    #expect(upperLower.days.count == 4 && upperLower.recommendedFor.focus == .balanced)
    #expect(upperLower.suggestedWeek == ["upper-a", "lower-a", nil, "upper-b", "lower-b", nil, nil])
    let fullBody = try #require(lib.programTemplate(id: "full-body"))
    #expect(fullBody.days.count == 3 && fullBody.days.allSatisfy { $0.exercises.count == 6 })
    #expect(fullBody.suggestedWeek == ["full-a", nil, "full-b", nil, "full-c", nil, nil])
    let runner = try #require(lib.programTemplate(id: "runner-strength"))
    #expect(runner.recommendedFor.focus == .endurance && runner.sessionsPerWeek == 5)
    #expect(runner.days.filter { $0.kind == .run }.map { $0.run?.type } == [.easy, .intervals, .long])
    #expect(runner.suggestedWeek == ["easy-run", "strength-a", nil, "intervals", "strength-b", nil, "long-run"])
}

@Test func hyroxMatchesItsFrame() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let hyrox = try #require(lib.programTemplate(id: "hyrox"))
    #expect(hyrox.recommendedFor == TemplateRecommendation(focus: .endurance, daysPerWeek: [5]) && hyrox.sessionsPerWeek == 5)
    #expect(hyrox.suggestedWeek == ["functional-strength", "easy-run", "stations", nil, "course-stations", "long-run", nil])
    #expect(hyrox.days.filter { $0.kind == .run }.map { $0.run } == [
        RunTarget(type: .easy, targetMinutes: 40), RunTarget(type: .long, targetMinutes: 60)
    ])
    #expect(hyrox.days.map(\.id) == ["functional-strength", "easy-run", "stations", "long-run", "course-stations", "simulation"])
    let mixed = hyrox.days.filter { $0.mixedCircuit != nil }
    #expect(mixed.map(\.id) == ["course-stations", "simulation"])
    #expect(mixed.map { $0.mixedCircuit?.steps.count } == [8, 16])
    #expect(mixed.allSatisfy { $0.kind == .strength && $0.exercises.isEmpty && $0.run == nil && $0.mixedCircuit?.rounds == 1 })
    #expect(mixed.map { $0.name.fr } == ["Course + stations", "Simulation Hyrox"])
    #expect(mixed.map { $0.name.en } == ["Run + stations", "Hyrox simulation"])
    #expect(mixed.allSatisfy { $0.mixedCircuit?.steps.allSatisfy { $0.loadKg == nil } == true })
    let rows: [Row] = [
        Row("functional-strength", "back-squat-barbell", 4, 5, 8, 8, 180),
        Row("functional-strength", "romanian-deadlift-barbell", 3, 6, 10, 8, 120),
        Row("functional-strength", "walking-lunge-dumbbell", 3, 10, 12, 8, 90),
        Row("functional-strength", "barbell-row", 3, 8, 10, 8, 90),
        Row("functional-strength", "overhead-press-barbell", 3, 6, 10, 8, 90),
        Row("functional-strength", "farmers-carry", 3, 40, 60, 8, 90),
        Row("stations", "ski-erg", 4, 60, 60, 8, 60, 1), Row("stations", "wall-ball", 4, 15, 20, 8, 60, 1),
        Row("stations", "sled-push", 4, 20, 30, 8, 120, 1),
        Row("stations", "rowing-machine", 3, 60, 60, 8, 60, 2), Row("stations", "burpee-broad-jump", 3, 8, 10, 8, 60, 2),
        Row("stations", "walking-lunge-dumbbell", 3, 10, 12, 8, 60, 2), Row("stations", "farmers-carry", 3, 30, 45, 8, 120, 2)
    ]
    let flat = hyrox.days.flatMap { day in
        day.exercises.map { Row(day.id, $0.exercise, $0.sets, $0.repsMin, $0.repsMax, $0.targetRPE, $0.restSeconds, $0.supersetGroup) }
    }
    #expect(flat == rows)
}

@Test func hyroxSimulationFollowsTheRaceOrder() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let day = try #require(lib.programTemplate(id: "hyrox")?.days.first { $0.id == "simulation" })
    let circuit = try #require(day.mixedCircuit)
    #expect(circuit.steps.filter(\.isRun).allSatisfy { $0.target == .meters(1000) })
    #expect(circuit.steps.enumerated().allSatisfy { $0.element.isRun == $0.offset.isMultiple(of: 2) })
    let stations = circuit.steps.filter { !$0.isRun }
    #expect(stations.map(\.exerciseID) == ["ski-erg", "sled-push", "sled-pull", "burpee-broad-jump", "rowing-machine",
                                           "farmers-carry", "walking-lunge-dumbbell", "wall-ball"])
    #expect(stations.map(\.target) == [.meters(1000), .meters(50), .meters(50), .meters(80), .meters(1000),
                                       .meters(200), .meters(100), .reps(100)])
    #expect(circuit.runMeters == 8000)
}

@Test func hyroxRunPlusStationsIsAShortCircuit() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let day = try #require(lib.programTemplate(id: "hyrox")?.days.first { $0.id == "course-stations" })
    let circuit = try #require(day.mixedCircuit)
    #expect(circuit.steps.map(\.exerciseID) == ["running", "ski-erg", "running", "sled-push", "running", "rowing-machine",
                                                "running", "wall-ball"])
    #expect(circuit.steps.map(\.target) == [.meters(1000), .meters(1000), .meters(1000), .meters(50), .meters(1000),
                                            .meters(1000), .meters(1000), .reps(100)])
    #expect(circuit.runMeters == 4000)
}

@Test func coreHoldsLastRealisticSeconds() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let holds = lib.programTemplates.flatMap { template in
        template.days.flatMap { day in
            day.exercises.filter { lib.exercise(id: $0.exercise)?.tracksDuration == true }
                .map { "\(template.id)/\($0.exercise) \($0.repsMin)-\($0.repsMax)" }
        }
    }
    #expect(holds.filter { !$0.hasPrefix("hyrox/") } == [
        "upper-lower/plank 30-45", "full-body/plank 30-45",
        "runner-strength/side-plank 20-30", "runner-strength/copenhagen-plank 15-20"
    ])
}
