import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

private let wallBall = ExerciseReference.content(id: "wall-ball")

/// A mixed session (100 wall balls timed between two runs) is no history for the exercise sheet: its chart, recent lines,
/// best set, trend and plateau only read the ordinary sessions.
@MainActor @Test func theExerciseSheetLeavesMixedSessionsOut() async throws {
    let fixture = TrainFixture()
    let circuit = MixedCircuit(rounds: 1, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
                                                  MixedStep(exerciseID: "wall-ball", target: .reps(100), loadKg: 9)])
    let day = RoutineDay(order: 0, name: "Course + stations", kind: .strength, mixedCircuit: circuit)
    let created = TrainClock.date(month: 10, day: 1, hour: 9)
    try await fixture.activate(Program(name: "Hyrox", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil],
                                       days: [day], createdAt: created, updatedAt: created))
    try await fixture.log(wallBall, on: TrainClock.date(month: 10, day: 12, hour: 18), sets: [LoggedSet(weightKg: 6, reps: 8)])
    for (day, routine) in [(20, day), (27, nil)] as [(Int, RoutineDay?)] {
        let start = TrainClock.date(month: 10, day: day, hour: 9)
        let sets = circuit.sequence.enumerated().map { order, position in
            WorkoutSet(order: order, exercise: .content(id: position.step.exerciseID), exerciseName: position.step.exerciseID,
                       setType: .working, actualWeightKg: position.step.loadKg, actualReps: position.step.isRun ? nil : 100,
                       durationSeconds: 300, completedAt: start)
        }
        // The second one belongs to a day that no longer exists: it still looks saved by the mixed flow.
        try await fixture.environment.workouts.save(WorkoutSession(
            startedAt: start, endedAt: start.addingTimeInterval(600), kind: .strength, source: .pulse, status: .completed,
            routineDayID: routine?.id ?? UUID(), title: "Course + stations", sets: sets, createdAt: start, updatedAt: start))
    }
    let model = ExerciseSheetModel(environment: fixture.environment, reference: wallBall)
    await model.load()
    #expect(model.recentSessions.count == 1)
    #expect(model.recentSessions.first?.setsText == "6 × 8")
    #expect(model.chart.count == 1)
    #expect(model.history.count == 1)
}
