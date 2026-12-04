import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing
@testable import TrainFeature

private let bench = ExerciseReference.content(id: "bench-press-barbell")
private let pullUp = ExerciseReference.content(id: "pull-up")
private let squat = ExerciseReference.content(id: "back-squat-barbell")

/// Une séance « Push » avec ses objectifs : développé couché 80 × 10 puis 80 × 9 pour 80 × 10 (manqué), tractions 8 pour 8
/// (atteint), squat sans objectif (premier passage, aucune charge proposée).
@MainActor
private func pushWithGoals(_ fixture: TrainFixture) async throws -> WorkoutSession {
    let date = TrainClock.date(month: 10, day: 12, hour: 18)
    func set(_ order: Int, _ exercise: ExerciseReference, _ type: SetType = .working, planned: (Double?, Int?),
             done: (Double?, Int)) -> WorkoutSet {
        WorkoutSet(order: order, exercise: exercise, exerciseName: "Exercice", setType: type, plannedWeightKg: planned.0,
                   plannedReps: planned.1, actualWeightKg: done.0, actualReps: done.1, completedAt: date)
    }
    let session = WorkoutSession(
        startedAt: date, endedAt: date.addingTimeInterval(3_600), kind: .strength, source: .pulse, status: .completed,
        title: "Push",
        sets: [set(0, bench, .warmup, planned: (40, 10), done: (40, 10)),
               set(1, bench, planned: (80, 10), done: (80, 10)),
               set(2, bench, planned: (80, 10), done: (80, 9)),
               set(3, pullUp, planned: (nil, 8), done: (nil, 8)),
               set(4, squat, planned: (nil, 5), done: (100, 5))],
        createdAt: date, updatedAt: date)
    try await fixture.environment.workouts.save(session)
    return session
}

@MainActor @Test func historyLineCountsTheExercisesThatReachedTheirGoal() async throws {
    let fixture = TrainFixture()
    _ = try await pushWithGoals(fixture)
    let model = HistoryModel(environment: fixture.environment)
    await model.load()
    let line = try #require(model.months.first?.sessions.first)
    #expect(line.goals == GoalTally(reached: 1, total: 2))
    #expect(TrainText.goals(line.goals) == "Objectifs atteints : 1/2 exercices")
    #expect(TrainText.goalsSpoken(line.goals) == "objectifs atteints : 1 exercice sur 2")
    #expect(TrainText.historyRowSpoken(line, spokenDate: "lundi 12 octobre").hasSuffix("objectifs atteints : 1 exercice sur 2"))
}

@MainActor @Test func goalTextsAgreeInNumber() {
    #expect(TrainText.goals(GoalTally(reached: 1, total: 1)) == "Objectifs atteints : 1/1 exercice")
    #expect(TrainText.goals(GoalTally()) == nil)
    #expect(TrainText.goalsSpoken(GoalTally(reached: 4, total: 5)) == "objectifs atteints : 4 exercices sur 5")
}

@MainActor @Test func detailMarksReachedSetsAndShowsTheMissedGoal() async throws {
    let fixture = TrainFixture()
    let session = try await pushWithGoals(fixture)
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    let benchSets = try #require(model.blocks.first?.sets)
    #expect(benchSets.map(\.goal) == [nil, .reached, .missed(target: "80 × 10", spokenTarget: "80 kilos, 10 répétitions")])
    #expect(model.blocks[1].sets.map(\.goal) == [.reached])
    #expect(model.blocks[2].sets.map(\.goal) == [nil])
    #expect(model.goalsText == "Objectifs atteints : 1/2 exercices")
    #expect(model.headerSpokenText.contains("objectifs atteints : 1 exercice sur 2"))
    #expect(TrainText.sessionSetSpoken(benchSets[1]).hasSuffix("objectif atteint"))
    #expect(TrainText.sessionSetSpoken(benchSets[2]).hasSuffix("objectif manqué : 80 kilos, 10 répétitions"))
}

@MainActor @Test func aSessionWithoutGoalsSaysNothing() async throws {
    let fixture = TrainFixture()
    let session = try await fixture.log(on: TrainClock.date(month: 10, day: 12, hour: 18), sets: [LoggedSet(weightKg: 80, reps: 5)])
    let model = SessionDetailModel(environment: fixture.environment, sessionID: session.id)
    await model.load()
    #expect(model.goalsText == nil)
    #expect(model.blocks.first?.sets.first?.goal == nil)
}
