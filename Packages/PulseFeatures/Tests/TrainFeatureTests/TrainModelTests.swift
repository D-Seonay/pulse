// swiftlint:disable force_unwrapping
import Foundation
import PulseContent
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing
@testable import TrainFeature

/// An unreadable profile repository.
private actor UnreadableProfileRepository: ProfileRepository {
    enum Failure: Error { case unreadable }

    func load() async throws -> UserProfile? { throw Failure.unreadable }
    func save(_ profile: UserProfile) async throws {}
    func delete(id: UUID) async throws {}
    func update(_ transform: @Sendable (inout UserProfile) throws -> Void) async throws -> ProfileUpdate? {
        throw Failure.unreadable
    }
}

/// PPL: Push on Monday and Thursday, Pull on Tuesday and Friday, Legs on Wednesday; `run` adds a jog on Saturday.
func pplProgram(withRun run: Bool = false) -> Program {
    func strength(_ order: Int, _ name: String, _ exerciseID: String) -> RoutineDay {
        RoutineDay(order: order, name: name, kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: .content(id: exerciseID), sets: 3, repsMin: 8, repsMax: 10,
                            targetRPE: 8, restSeconds: 120),
            RoutineExercise(order: 1, exercise: .content(id: exerciseID), sets: 3, repsMin: 10, repsMax: 12,
                            targetRPE: 7, restSeconds: 90)
        ])
    }
    let push = strength(0, "Push", "bench-press-barbell")
    let pull = strength(1, "Pull", "bench-press-barbell")
    let legs = strength(2, "Legs", "bench-press-barbell")
    let footing = RoutineDay(order: 3, name: "Footing", kind: .run, runType: .easy, runTargetMinutes: 40)
    let days = run ? [push, pull, legs, footing] : [push, pull, legs]
    let layout: [UUID?] = [push.id, pull.id, legs.id, push.id, pull.id, run ? footing.id : nil, nil]
    let created = TrainClock.date(day: 1, hour: 9)
    return Program(name: "PPL", sessionsPerWeek: run ? 6 : 5, weekLayout: layout, days: days, createdAt: created, updatedAt: created)
}

@MainActor @Test func trainModelListsRoutinesWithTheirWeekdays() async throws {
    let fixture = TrainFixture()
    try await fixture.activate(pplProgram())
    try await fixture.scoreToday(.normal)
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.routines.map(\.day.name) == ["Push", "Pull", "Legs"])
    #expect(model.routines[0].weekdays == [.monday, .thursday])
    #expect(model.routines[1].weekdays == [.tuesday, .friday])
    #expect(model.routines[2].weekdays == [.wednesday])
    #expect(model.routines[0].exerciseCount == 2)
    // 6 sets: 6 × 45 s of effort, 3 × 120 s and 2 × 90 s of rest (none after the last set) = 810 s, so 15 min.
    #expect(model.routines[0].estimatedMinutes == 15)
    #expect(model.today?.status == .adjusted)
    #expect(model.today?.originalDay?.name == "Push")
    #expect(model.program?.name == "PPL")
    #expect(model.errorMessage == nil)
}

@MainActor @Test func trainModelWithoutScoreKeepsThePlannedSession() async throws {
    let fixture = TrainFixture()
    try await fixture.activate(pplProgram())
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.today?.status == .planned)
    #expect(model.today?.originalDay?.name == "Push")
}

@MainActor @Test func trainModelWithoutProgramShowsNoRoutines() async throws {
    let fixture = TrainFixture()
    try await fixture.profiles.save(UserProfile(onboardingCompletedAt: fixture.now, createdAt: fixture.now, updatedAt: fixture.now))
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.program == nil)
    #expect(model.routines.isEmpty)
    #expect(model.today?.plannedDay == .noProgram)
    #expect(model.nextRun == nil)
    #expect(model.errorMessage == nil)
}

@MainActor @Test func trainModelFindsTheNextRun() async throws {
    let fixture = TrainFixture()
    try await fixture.activate(pplProgram(withRun: true))
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.nextRun?.day.name == "Footing")
    #expect(model.nextRun?.weekday == .saturday)
    #expect(model.nextRunDaysAhead == 5)
    #expect(model.runSubtitle.hasSuffix(" · prévue samedi"))
    #expect(model.routines.last?.estimatedMinutes == 40)
}

@MainActor @Test func trainModelShowsTodaysRunAsTheNextRun() async throws {
    let fixture = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await fixture.activate(pplProgram(withRun: true))
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.nextRun?.weekday == .saturday)
    #expect(model.nextRunDaysAhead == 0)
    #expect(model.today?.plannedDay == .run(model.nextRun!.day))
}

@MainActor @Test func trainModelReportsAReadFailure() async {
    let fixture = TrainFixture(profiles: UnreadableProfileRepository())
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.errorMessage != nil)
    #expect(model.routines.isEmpty)
    #expect(model.today == nil)
    #expect(!model.showsNoRoutine)
}
/// A write that arrives during a read (import, deleted session): the requested re-read happens after it (#207).
@MainActor @Test func trainModelRefreshDuringARefreshRereadsAfterIt() async throws {
    let profiles = GatedProfileRepository(base: InMemoryProfileRepository())
    let fixture = TrainFixture(profiles: profiles)
    let model = TrainModel(environment: fixture.environment)
    await profiles.armGate()
    let first = Task { await model.refresh() }
    guard await profiles.waitUntilSuspended() else {
        Issue.record("The read never suspended")
        return
    }

    // The read in progress read « aucun profil »; the program becomes active before it finishes.
    let program = pplProgram()
    try await fixture.activate(program)
    await model.refresh()
    #expect(model.isRefreshing, "The call during the read returns without reading")
    await profiles.releaseGate()
    await first.value

    #expect(model.program?.id == program.id, "The requested reload sees the program activated in the meantime")
    #expect(!model.isRefreshing && model.hasLoaded)
}
// swiftlint:enable force_unwrapping

@MainActor @Test func trainModelSaysWhenThereIsNoProgram() async throws {
    let fixture = TrainFixture()
    try await fixture.profiles.save(UserProfile(onboardingCompletedAt: fixture.now, createdAt: fixture.now, updatedAt: fixture.now))
    let model = TrainModel(environment: fixture.environment)
    // Before the first read, nothing says there is no program.
    #expect(!model.hasLoaded && !model.showsNoRoutine)
    await model.refresh()
    #expect(model.hasLoaded && model.showsNoRoutine)
    #expect(model.noRoutineText == "Aucun programme actif pour l'instant.")
    #expect(model.strengthSubtitle == "Aucun programme actif")
    #expect(model.runSubtitle == "Aucune course au programme")
}

/// An active program with no routine yet is not reported as « aucun programme actif »: the text says how to create the first one.
@MainActor @Test func trainModelTellsAnEmptyProgramFromNoProgram() async throws {
    let fixture = TrainFixture()
    let created = TrainClock.date(day: 1, hour: 9)
    try await fixture.activate(Program(name: "Vide", sessionsPerWeek: 0, weekLayout: Array(repeating: nil, count: 7), days: [],
                                       createdAt: created, updatedAt: created))
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.program != nil && model.showsNoRoutine)
    #expect(model.noRoutineText == "Ton programme n'a encore aucune routine : « Nouvelle » en crée une.")
}

@MainActor @Test func trainModelSaysNothingAboutTheProgramBeforeTheFirstRead() async throws {
    let fixture = TrainFixture()
    try await fixture.activate(pplProgram(withRun: true))
    let model = TrainModel(environment: fixture.environment)
    #expect(!model.showsNoRoutine)
    #expect(model.strengthSubtitle == "Séance du jour")
    #expect(model.runSubtitle == "Course du jour")
    await model.refresh()
    #expect(!model.showsNoRoutine)
    #expect(model.runSubtitle.hasSuffix(" · prévue samedi"))
}

/// Saturday and Sunday are rest days: the tile announces the next session, Push on Monday.
@MainActor @Test func trainModelNamesTheNextSessionOnARestDay() async throws {
    let saturday = TrainFixture(now: TrainClock.date(day: 7, hour: 9))
    try await saturday.activate(pplProgram())
    let model = TrainModel(environment: saturday.environment)
    await model.refresh()
    #expect(model.strengthSubtitle == "Repos · prochaine : Push, lundi")
    #expect(model.strengthSubtitleSpoken == "Repos, prochaine : Push, lundi")

    let sunday = TrainFixture(now: TrainClock.date(day: 8, hour: 9))
    try await sunday.activate(pplProgram())
    let next = TrainModel(environment: sunday.environment)
    await next.refresh()
    #expect(next.strengthSubtitle == "Repos · prochaine : Push, demain")
    // #168: under the « Repos » title in Planning, the line does not repeat « Repos ».
    #expect(model.restSubtitle == "Prochaine séance : Push, lundi")
    #expect(next.restSubtitle == "Prochaine séance : Push, demain")
}

@MainActor @Test func trainModelSummarisesTodaysStrengthSession() async throws {
    let fixture = TrainFixture()
    try await fixture.activate(pplProgram())
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.strengthSubtitle == "Push · ~ 15 min")
    #expect(model.strengthSubtitleSpoken == "Push, environ 15 minutes")
    #expect(model.restSubtitle == nil)
}

@MainActor @Test func trainModelAddsARoutineToTheActiveProgram() async throws {
    let fixture = TrainFixture()
    let now = fixture.now
    try await fixture.activate(ProgramEditor.emptyProgram(name: "PPL", now: now))
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    #expect(model.routines.isEmpty)
    let id = try await model.addRoutine(named: "Nouvelle routine")
    #expect(model.routines.map(\.day.id) == [id])
    #expect(model.routines.first?.day.name == "Nouvelle routine")
    #expect(model.routines.first?.weekdays.isEmpty == true)
}

@MainActor @Test func trainModelCannotAddARoutineWithoutAProgram() async throws {
    let fixture = TrainFixture()
    let model = TrainModel(environment: fixture.environment)
    await #expect(throws: ProgramEditorError.noProgram) { try await model.addRoutine(named: "Push") }
}

@MainActor @Test func trainModelOffersTheHevyImportOnlyWhileTheHistoryIsEmpty() async throws {
    let fixture = TrainFixture()
    try await fixture.activate(pplProgram())
    let model = TrainModel(environment: fixture.environment)
    #expect(model.hasHistory, "Nothing displayed before the first read")
    await model.refresh()
    #expect(!model.hasHistory)
    try await fixture.log(on: TrainClock.date(day: 2, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 8)])
    await model.refresh()
    #expect(model.hasHistory)
}

/// 8 rounds of a 1 km run and a SkiErg station: 16 steps, 8 km of running and 8 stations.
func hyroxSimulationDay() -> RoutineDay {
    let circuit = MixedCircuit(rounds: 8, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
                                                  MixedStep(exerciseID: "ski-erg", target: .meters(1_000))])
    return RoutineDay(order: 0, name: "Hyrox simulation", kind: .strength, mixedCircuit: circuit)
}

@MainActor @Test func trainSummaryOfAMixedDayCountsSteps() async throws {
    let fixture = TrainFixture()
    let day = hyroxSimulationDay()
    let created = TrainClock.date(day: 1, hour: 9)
    try await fixture.activate(Program(name: "Hyrox", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil],
                                       days: [day], createdAt: created, updatedAt: created))
    let model = TrainModel(environment: fixture.environment)
    await model.refresh()
    let routine = try #require(model.routines.first)
    #expect(routine.exerciseCount == 16)
    #expect(routine.estimatedMinutes == 80)
    #expect(TrainText.routineSubtitle(routine).hasPrefix("16 étapes · ~ 80 min"))
    #expect(TrainText.routineSubtitleSpoken(routine).hasPrefix("16 étapes, environ 1 heure 20 minutes"))
}
