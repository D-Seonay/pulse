import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

@MainActor @Test func launchingARoutineAppliesTodaysAdjustments() async throws {
    let fixture = TrainFixture()
    let program = pplProgram()
    try await fixture.activate(program)
    try await fixture.scoreToday(.moderateFatigue)
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    let push = try #require(program.days.first { $0.name == "Push" })
    let launch = try #require(model.launch(routine: push.id))
    #expect(launch.title == "Push" && launch.programID == program.id)
    #expect(launch.plannedDay == push && launch.day != push)
    #expect(!launch.applied.isEmpty && launch.refused.isEmpty)
    #expect(!launch.policy.allowsIncrease)
}

@MainActor @Test func launchingARoutineWithoutScoreKeepsItAsPlanned() async throws {
    let fixture = TrainFixture()
    let program = pplProgram()
    try await fixture.activate(program)
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    let pull = try #require(program.days.first { $0.name == "Pull" })
    let launch = try #require(model.launch(routine: pull.id))
    #expect(launch.day == pull && launch.applied.isEmpty && launch.refused.isEmpty)
    #expect(launch.policy.allowsIncrease)
}

@MainActor @Test func launchingARoutineHonoursTheOriginalSessionChoice() async throws {
    let fixture = TrainFixture()
    let program = pplProgram()
    try await fixture.activate(program)
    try await fixture.scoreToday(.moderateFatigue, originalChosen: true)
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    let push = try #require(program.days.first { $0.name == "Push" })
    let launch = try #require(model.launch(routine: push.id))
    #expect(launch.day == push && launch.applied.isEmpty && !launch.refused.isEmpty)
}

@MainActor @Test func launchingAnUnknownRoutineOrARunDoesNothing() async throws {
    let fixture = TrainFixture()
    let program = pplProgram(withRun: true)
    try await fixture.activate(program)
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    let footing = try #require(program.days.first { $0.kind == .run })
    #expect(model.launch(routine: UUID()) == nil)
    #expect(model.launch(routine: footing.id) == nil)
}

@MainActor @Test func theStrengthTileLaunchesTodaysSession() async throws {
    let monday = TrainFixture()
    try await monday.activate(pplProgram())
    try await monday.scoreToday(.moderateFatigue)
    let model = TrainModel(environment: monday.environment)
    await model.refresh()
    let launch = try #require(model.launchToday())
    #expect(launch.title == "Push" && !launch.applied.isEmpty)

    let saturday = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await saturday.activate(pplProgram())
    let restDay = TrainModel(environment: saturday.environment)
    await restDay.refresh()
    #expect(restDay.launchToday() == nil)

    let run = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await run.activate(pplProgram(withRun: true))
    let runDay = TrainModel(environment: run.environment)
    await runDay.refresh()
    #expect(runDay.launchToday() == nil)
}

@MainActor @Test func freeSessionUsesTodaysPolicy() async throws {
    let tired = TrainFixture()
    try await tired.activate(pplProgram())
    try await tired.scoreToday(.moderateFatigue)
    let tiredModel = TrainModel(environment: tired.environment)
    await tiredModel.refresh()
    let free = tiredModel.freeLaunch()
    #expect(free.title == "Séance libre" && free.day == nil && free.programID == nil)
    #expect(!free.policy.allowsIncrease)

    let rested = TrainFixture()
    try await rested.activate(pplProgram())
    try await rested.scoreToday(.normal)
    let restedModel = TrainModel(environment: rested.environment)
    await restedModel.refresh()
    #expect(restedModel.freeLaunch().policy.allowsIncrease)
}

@MainActor @Test func activeSessionIsReported() async throws {
    let fixture = TrainFixture()
    try await fixture.activate(pplProgram())
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.activeSessionTitle == nil)

    _ = try await fixture.activeSession.start(model.freeLaunch())
    await model.refresh()
    #expect(model.activeSessionTitle == "Séance libre")
}

@MainActor @Test func trainRunLaunchIsTodayPlannedRunOrFree() async throws {
    // Samedi : le footing du programme est la course du jour, et sous une fatigue modérée le fractionné devient une sortie facile.
    let saturday = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    let program = pplProgram(withRun: true)
    try await saturday.activate(program)
    let planned = TrainModel(environment: saturday.environment)
    await planned.refresh()
    let footing = try #require(program.days.first { $0.kind == .run })
    let launch = planned.runLaunch()
    #expect(launch.title == "Sortie facile" && launch.programID == program.id && launch.routineDayID == footing.id)
    #expect(launch.targetMinutes == 40 && launch.adjustmentNote == nil)

    let intervals = RoutineDay(order: 3, name: "Fractionné", kind: .run, runType: .intervals, runTargetMinutes: 30)
    var tough = pplProgram(withRun: true)
    tough.days = tough.days.filter { $0.kind == .strength } + [intervals]
    tough.weekLayout[5] = intervals.id
    let tired = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await tired.activate(tough)
    try await tired.scoreToday(.moderateFatigue)
    let adjustedModel = TrainModel(environment: tired.environment)
    await adjustedModel.refresh()
    #expect(adjustedModel.runLaunch().runType == .easy)
    #expect(adjustedModel.runLaunch().adjustmentNote == "au lieu du fractionné")

    // Un autre jour que celui de la course, ou sans programme : une course libre.
    let monday = TrainFixture()
    try await monday.activate(program)
    let other = TrainModel(environment: monday.environment)
    await other.refresh()
    #expect(other.nextRun != nil)
    #expect(other.runLaunch() == RunLaunch.free())
    #expect(TrainModel(environment: monday.environment).runLaunch() == RunLaunch.free())
}

@MainActor @Test func trainRunLaunchCarriesThePaceTargetOfRecentRuns() async throws {
    let saturday = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await saturday.activate(pplProgram(withRun: true))
    // Un 5 km en 25:00 dix jours plus tôt : la sortie facile du jour vise 6:00 à 6:30/km.
    let start = saturday.now.addingTimeInterval(-10 * 86_400)
    try await saturday.environment.workouts.save(WorkoutSession(
        startedAt: start, endedAt: start.addingTimeInterval(1_500), kind: .run, source: .pulse, status: .completed,
        title: "Course", durationMinutes: 25, distanceMeters: 5_000, createdAt: start, updatedAt: start))
    let model = TrainModel(environment: saturday.environment)
    await model.refresh()
    let target = try #require(model.runLaunch().paceTarget)
    #expect(target.kind == .steady && target.range == RunPaceRange(fastest: 360, slowest: 390))
    #expect(target.source == RunPaceEffort(meters: 5_000, seconds: 1_500, date: start))

    // En fatigue modérée, la cible glisse de 10 s/km.
    try await saturday.scoreToday(.moderateFatigue)
    await model.refresh()
    #expect(model.runLaunch().paceTarget?.range == RunPaceRange(fastest: 370, slowest: 400))
    // Sans course récente, pas de cible.
    let empty = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await empty.activate(pplProgram(withRun: true))
    let none = TrainModel(environment: empty.environment)
    await none.refresh()
    #expect(none.runLaunch().paceTarget == nil)
}

@MainActor @Test func aRunRoutineLaunchesItsOwnRunAdjustedOnlyOnItsDay() async throws {
    let intervals = RoutineDay(order: 3, name: "Fractionné", kind: .run, runType: .intervals, runTargetMinutes: 30)
    var tough = pplProgram(withRun: true)
    tough.days = tough.days.filter { $0.kind == .strength } + [intervals]
    tough.weekLayout[5] = intervals.id

    // Un autre jour que celui de la course : la course telle qu'au programme, sans l'ajustement du jour.
    let monday = TrainFixture()
    try await monday.activate(tough)
    try await monday.scoreToday(.moderateFatigue)
    let other = TrainModel(environment: monday.environment)
    await other.refresh()
    let planned = try #require(other.runLaunch(routine: intervals.id))
    #expect(planned.routineDayID == intervals.id && planned.programID == tough.id)
    #expect(planned.runType == .intervals && planned.targetMinutes == 30 && planned.adjustmentNote == nil)

    // Le jour de la course : ajustée comme sur l'accueil.
    let saturday = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await saturday.activate(tough)
    try await saturday.scoreToday(.moderateFatigue)
    let today = TrainModel(environment: saturday.environment)
    await today.refresh()
    #expect(today.runLaunch(routine: intervals.id)?.runType == .easy)

    // Une routine de musculation ou un jour inconnu ne se lancent pas en course.
    let push = try #require(tough.days.first { $0.kind == .strength })
    #expect(other.runLaunch(routine: push.id) == nil)
    #expect(other.runLaunch(routine: UUID()) == nil)
}

/// Une ligne de la semaine datée d'aujourd'hui (samedi 7 novembre) : `routineDayID` nul pour un jour de repos.
private func override(_ routineDay: RoutineDay?, for program: Program) -> ScheduledDay {
    let date = TrainClock.date(day: 7, hour: 0)
    return ScheduledDay(date: date, programID: program.id, routineDayID: routineDay?.id, title: routineDay?.name ?? "Repos",
                        kind: routineDay?.kind == .run ? .run : routineDay == nil ? .rest : .strength, status: .planned,
                        createdAt: date, updatedAt: date)
}

/// Le bouton « Courir » dit ce qu'il lance, d'après la semaine datée et non la semaine type.
@MainActor @Test func runStartLabelFollowsTheDatedWeek() async throws {
    let program = pplProgram(withRun: true)

    // La semaine type place le footing aujourd'hui, mais il a été déplacé : course libre, et le libellé le dit.
    let moved = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await moved.activate(program)
    try await moved.scheduled.save(override(nil, for: program))
    let movedModel = TrainModel(environment: moved.environment)
    await movedModel.refresh()
    // La tuile ne dit pas « aujourd'hui » : la prochaine course est celle de samedi prochain, dans 7 jours.
    #expect(movedModel.nextRun?.weekday == .saturday && movedModel.nextRunDaysAhead == 7)
    #expect(movedModel.runSubtitle.hasSuffix(" · prévue samedi prochain"))
    #expect(movedModel.runLaunch() == RunLaunch.free() && !movedModel.runLaunchIsPlanned)
    #expect(movedModel.runStartLabel == "Lancer une course libre")

    // L'inverse : un lundi sans course dans la semaine type, mais la semaine datée y place le footing.
    let monday = TrainFixture()
    try await monday.activate(program)
    let footing = try #require(program.days.first { $0.kind == .run })
    let date = TrainClock.date(day: 2, hour: 0)
    try await monday.scheduled.save(ScheduledDay(
        date: date, programID: program.id, routineDayID: footing.id, title: footing.name, kind: .run, status: .planned,
        createdAt: date, updatedAt: date))
    let placed = TrainModel(environment: monday.environment)
    await placed.refresh()
    #expect(placed.daysUntil(.saturday) == 5)
    // La tuile suit la semaine datée, comme la carte du jour : la course est aujourd'hui.
    #expect(placed.nextRun?.weekday == .monday && placed.nextRunDaysAhead == 0)
    #expect(placed.runSubtitle.hasSuffix(" · aujourd'hui"))
    #expect(placed.runLaunch().routineDayID == footing.id && placed.runLaunchIsPlanned)
    #expect(placed.runStartLabel == "Lancer la course du jour")

    // Sans override, la course du jour de la semaine type : le libellé reste « la course du jour ».
    let plain = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await plain.activate(program)
    let plainModel = TrainModel(environment: plain.environment)
    await plainModel.refresh()
    #expect(plainModel.runStartLabel == "Lancer la course du jour")
}

/// « Mes routines » lance une routine sans ce que la douleur en cours écarte, comme la séance du jour (#245, #272).
@MainActor @Test func launchingARoutineSetsAsideWhatAnActivePainRulesOut() async throws {
    let fixture = TrainFixture()
    var program = pplProgram()
    let overheadPress = ExerciseReference.content(id: "overhead-press-barbell")
    // Pull n'est pas la séance du lundi : elle ne passe que par « Mes routines ».
    let pullIndex = try #require(program.days.firstIndex { $0.name == "Pull" })
    program.days[pullIndex].exercises.append(RoutineExercise(order: 2, exercise: overheadPress, sets: 3, repsMin: 6, repsMax: 8,
                                                             targetRPE: 8, restSeconds: 120))
    try await fixture.activate(program)
    try await fixture.reportPain(.shoulders)
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    let pull = program.days[pullIndex]
    let launch = try #require(model.launch(routine: pull.id))
    #expect(launch.day?.exercises.contains { $0.exercise == overheadPress } == false)
    #expect(launch.day?.exercises.count == 2)
    // Le programme enregistré garde l'exercice.
    let stored = try #require(try await fixture.programs.program(id: program.id))
    #expect(stored.days[pullIndex].exercises.contains { $0.exercise == overheadPress })
}

/// Sans douleur en cours, la même routine part entière.
@MainActor @Test func launchingARoutineWithoutPainKeepsEveryExercise() async throws {
    let fixture = TrainFixture()
    var program = pplProgram()
    let overheadPress = ExerciseReference.content(id: "overhead-press-barbell")
    let pullIndex = try #require(program.days.firstIndex { $0.name == "Pull" })
    program.days[pullIndex].exercises.append(RoutineExercise(order: 2, exercise: overheadPress, sets: 3, repsMin: 6, repsMax: 8,
                                                             targetRPE: 8, restSeconds: 120))
    try await fixture.activate(program)
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    let launch = try #require(model.launch(routine: program.days[pullIndex].id))
    #expect(launch.day?.exercises.contains { $0.exercise == overheadPress } == true)
}

/// Un jour mesuré, « Douleur aiguë » au check-in bloque la hausse de charge, « Marquées » non (#273) : la réponse arrive
/// jusqu'à la politique des routines, de la séance du jour et de la séance libre.
@MainActor @Test func anAcutePainAtTheCheckInBlocksTheIncreaseOnAMeasuredDay() async throws {
    for (pain, allowed) in [(0, false), (1, true), (2, true)] {
        let fixture = TrainFixture()
        let program = pplProgram()
        try await fixture.activate(program)
        try await fixture.scoreToday(.normal)
        try await fixture.checkInToday(pain: pain)
        let model = TrainModel(environment: fixture.environment)
        await model.refresh()
        let pull = try #require(program.days.first { $0.name == "Pull" })
        #expect(model.launch(routine: pull.id)?.policy.allowsIncrease == allowed)
        #expect(model.launchToday()?.policy.allowsIncrease == allowed)
        #expect(model.freeLaunch().policy.allowsIncrease == allowed)
    }
}

/// La routine du jour lancée depuis « Mes routines » et la tuile « Séance du jour » (`launchToday()`) partent exactement du même
/// jour : l'ajustement aux douleurs ne s'applique qu'une fois, remplaçant compris (#272).
@MainActor @Test func todaysRoutineFromTheListMatchesTheStrengthTile() async throws {
    let fixture = TrainFixture()
    var program = pplProgram()
    let pushIndex = try #require(program.days.firstIndex { $0.name == "Push" })
    // Un développé militaire (retiré : ses alternatives sollicitent aussi l'épaule) et un écarté aux haltères (remplacé).
    for (offset, id) in ["overhead-press-barbell", "dumbbell-fly"].enumerated() {
        program.days[pushIndex].exercises.append(RoutineExercise(order: 2 + offset, exercise: .content(id: id), sets: 3,
                                                                 repsMin: 8, repsMax: 12, targetRPE: 8, restSeconds: 90))
    }
    try await fixture.activate(program)
    try await fixture.scoreToday(.moderateFatigue)
    try await fixture.reportPain(.shoulders)
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    let fromTile = try #require(model.launchToday())
    let fromList = try #require(model.launch(routine: program.days[pushIndex].id))
    #expect(fromList == fromTile)
    let exercises = try #require(fromList.plannedDay?.exercises.map(\.exercise))
    #expect(!exercises.contains(.content(id: "overhead-press-barbell")) && !exercises.contains(.content(id: "dumbbell-fly")))
    #expect(exercises.count == 3)
}
