import Foundation
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing
@testable import TrainFeature

/// A mixed session of `day` started at `start`: one set per step, `seconds` long each, `order` = sequence index.
@MainActor
private func mixedSession(_ fixture: TrainFixture, day: RoutineDay, start: Date, seconds: Int) async throws -> WorkoutSession {
    let circuit = try #require(day.mixedCircuit)
    let sets = circuit.sequence.enumerated().map { index, position in
        WorkoutSet(order: index, exercise: .content(id: position.step.exerciseID), exerciseName: position.step.exerciseID,
                   setType: .working, durationSeconds: seconds, completedAt: start)
    }
    let session = WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(3_600), kind: .strength, source: .pulse,
                                 status: .completed, routineDayID: day.id, title: day.name, sets: sets, createdAt: start,
                                 updatedAt: start)
    try await fixture.environment.workouts.save(session)
    return session
}

@MainActor @Test func detailOfAMixedSessionShowsItsRecap() async throws {
    let fixture = TrainFixture()
    let day = hyroxSimulationDay()
    let created = TrainClock.date(day: 1, hour: 9)
    try await fixture.activate(Program(name: "Hyrox", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil],
                                       days: [day], createdAt: created, updatedAt: created))
    _ = try await mixedSession(fixture, day: day, start: TrainClock.date(day: 3, hour: 9), seconds: 100)
    let latest = try await mixedSession(fixture, day: day, start: TrainClock.date(day: 10, hour: 9), seconds: 90)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: latest.id)
    await model.load()
    let recap = try #require(model.mixedRecap)
    #expect(recap.rows.count == 16)
    #expect(recap.totalSeconds == 16 * 90)
    #expect(recap.runSeconds == 8 * 90)
    #expect(recap.rows.allSatisfy { $0.deltaSeconds == -10 })
    #expect(recap.totalDeltaSeconds == -160)
    #expect(model.summaryText.contains("16 étapes"))
    #expect(!model.canSaveAsRoutine)
    // The first session of the day has nothing to compare with.
    let first = SessionDetailModel(environment: fixture.environment, sessionID: try #require(
        try await fixture.environment.workouts.sessionHeaders(from: .distantPast, to: .distantFuture).first?.id))
    await first.load()
    #expect(first.mixedRecap?.rows.allSatisfy { $0.deltaSeconds == nil } == true)
}

@MainActor @Test func detailOfAStrengthSessionIsUnchanged() async throws {
    let fixture = TrainFixture()
    try await fixture.activate(pplProgram())
    let session = try await hevyPush(fixture)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    #expect(model.mixedRecap == nil)
    #expect(model.blocks.count == 2)
    #expect(model.canSaveAsRoutine)
}

/// Two identical stations in a round, done in the same time, must still give distinct rows.
@MainActor @Test func mixedLinesHaveUniqueIds() async throws {
    let fixture = TrainFixture()
    let station = MixedStep(exerciseID: "ski-erg", target: .meters(500))
    let circuit = MixedCircuit(rounds: 2, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
                                                  station, station])
    let day = RoutineDay(order: 0, name: "Custom", kind: .strength, mixedCircuit: circuit)
    let created = TrainClock.date(day: 1, hour: 9)
    try await fixture.activate(Program(name: "Custom", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil],
                                       days: [day], createdAt: created, updatedAt: created))
    let session = try await mixedSession(fixture, day: day, start: TrainClock.date(day: 3, hour: 9), seconds: 60)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    let ids = model.mixedLines.map(\.id)
    #expect(ids.count == 6)
    #expect(Set(ids).count == ids.count)
}

/// A strength session of `day` from its fallback stations, as « Saisir une séance passée » or an older app version saves it.
@MainActor
private func fallbackSession(_ fixture: TrainFixture, day: RoutineDay, start: Date) async throws -> WorkoutSession {
    let sets = ["ski-erg", "wall-balls"].enumerated().map { order, id in
        WorkoutSet(order: order, exercise: .content(id: id), exerciseName: id, setType: .working, actualWeightKg: 6,
                   actualReps: 20, completedAt: start)
    }
    let session = WorkoutSession(startedAt: start, endedAt: start.addingTimeInterval(1_800), kind: .strength, source: .pulse,
                                 status: .completed, routineDayID: day.id, title: day.name, sets: sets, createdAt: start,
                                 updatedAt: start)
    try await fixture.environment.workouts.save(session)
    return session
}

@MainActor private func activateSimulation(_ fixture: TrainFixture) async throws -> RoutineDay {
    let day = hyroxSimulationDay()
    let created = TrainClock.date(day: 1, hour: 9)
    try await fixture.activate(Program(name: "Hyrox", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil],
                                       days: [day], createdAt: created, updatedAt: created))
    return day
}

/// A strength session of a mixed day that the mixed flow did not save shows the ordinary set list.
@MainActor @Test func aStrengthSessionOfAMixedDayShowsItsSets() async throws {
    let fixture = TrainFixture()
    let day = try await activateSimulation(fixture)
    let session = try await fallbackSession(fixture, day: day, start: TrainClock.date(day: 3, hour: 9))
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    #expect(model.mixedRecap == nil)
    #expect(model.blocks.count == 2)
    #expect(model.summaryText.contains("2 séries"))
}

/// The previous session of a mixed session is the last one the mixed flow saved, not a strength session logged in between.
@MainActor @Test func aMixedSessionIsNotComparedWithAStrengthSessionOfTheDay() async throws {
    let fixture = TrainFixture()
    let day = try await activateSimulation(fixture)
    _ = try await mixedSession(fixture, day: day, start: TrainClock.date(day: 3, hour: 9), seconds: 100)
    _ = try await fallbackSession(fixture, day: day, start: TrainClock.date(day: 6, hour: 9))
    let latest = try await mixedSession(fixture, day: day, start: TrainClock.date(day: 10, hour: 9), seconds: 90)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: latest.id)
    await model.load()
    let recap = try #require(model.mixedRecap)
    #expect(recap.rows.allSatisfy { $0.deltaSeconds == -10 })
}

/// The day is gone (its program deleted): a session saved by the mixed flow keeps its recap, rebuilt from its sets; any
/// other session of that day shows its sets.
@MainActor @Test func withoutItsDayAMixedSessionKeepsItsRecap() async throws {
    let fixture = TrainFixture()
    let day = hyroxSimulationDay()
    _ = try await mixedSession(fixture, day: day, start: TrainClock.date(day: 3, hour: 9), seconds: 100)
    let latest = try await mixedSession(fixture, day: day, start: TrainClock.date(day: 10, hour: 9), seconds: 90)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: latest.id)
    await model.load()
    let recap = try #require(model.mixedRecap)
    #expect(recap.rows.count == 16)
    #expect(recap.rows.allSatisfy { $0.deltaSeconds == -10 })

    let strength = try await fallbackSession(fixture, day: day, start: TrainClock.date(day: 11, hour: 9))
    let other = SessionDetailModel(environment: fixture.environment, sessionID: strength.id)
    await other.load()
    #expect(other.mixedRecap == nil)
}

/// A stopped mixed session counts only its completed steps: the tile says so. A weighted station gives no tonnage either.
@MainActor @Test func aStoppedMixedSessionSaysItsTimeIsTheStepsDone() async throws {
    let fixture = TrainFixture()
    let circuit = MixedCircuit(rounds: 1, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
                                                  MixedStep(exerciseID: "wall-ball", target: .reps(100), loadKg: 6),
                                                  MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000))])
    let day = RoutineDay(order: 0, name: "Course + stations", kind: .strength, mixedCircuit: circuit)
    let created = TrainClock.date(day: 1, hour: 9)
    try await fixture.activate(Program(name: "Hyrox", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil],
                                       days: [day], createdAt: created, updatedAt: created))
    func save(steps: Int, on date: Date) async throws -> WorkoutSession {
        let sets = circuit.sequence.prefix(steps).enumerated().map { order, position in
            WorkoutSet(order: order, exercise: .content(id: position.step.exerciseID), exerciseName: position.step.exerciseID,
                       setType: .working, actualWeightKg: position.step.loadKg, actualReps: position.step.isRun ? nil : 100,
                       durationSeconds: 300, completedAt: date)
        }
        let session = WorkoutSession(startedAt: date, endedAt: date.addingTimeInterval(1_200), kind: .strength, source: .pulse,
                                     status: .completed, routineDayID: day.id, title: day.name, durationMinutes: 20, sets: sets,
                                     createdAt: date, updatedAt: date)
        try await fixture.environment.workouts.save(session)
        return session
    }
    let stopped = try await save(steps: 2, on: TrainClock.date(day: 3, hour: 9))
    let model = SessionDetailModel(environment: fixture.environment, sessionID: stopped.id)
    await model.load()
    #expect(model.mixedTotalTitle == "Temps des étapes faites")
    #expect(model.summaryText == "20 min · 2 étapes")
    #expect(!model.summarySpokenText.contains("kilo"))

    let done = try await save(steps: 3, on: TrainClock.date(day: 4, hour: 9))
    let full = SessionDetailModel(environment: fixture.environment, sessionID: done.id)
    await full.load()
    #expect(full.mixedTotalTitle == "Temps total")
    #expect(full.summaryText == "20 min · 3 étapes")
}
