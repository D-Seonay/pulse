import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

/// A mixed day in the routine editor: it can only be renamed. Its steps are read-only and its circuit is never touched.
@MainActor
private struct MixedRoutineSetup {
    static let circuit = MixedCircuit(rounds: 2, steps: [
        MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
        MixedStep(exerciseID: "sled-push", target: .meters(50), loadKg: 102)
    ])
    let fixture = TrainFixture()
    let program: Program
    let day: RoutineDay

    init() async throws {
        var day = RoutineDay(order: 0, name: "Course + stations", kind: .strength,
                             exercises: [RoutineExercise(order: 0, exercise: .content(id: "sled-push"), sets: 1, repsMin: 8,
                                                         repsMax: 12, targetRPE: 8, restSeconds: 90)])
        day.mixedCircuit = Self.circuit
        let created = TrainClock.date(day: 1, hour: 9)
        program = Program(name: "Hyrox", sessionsPerWeek: 1, weekLayout: [day.id, nil, nil, nil, nil, nil, nil], days: [day],
                          createdAt: created, updatedAt: created)
        self.day = day
        try await fixture.activate(program)
    }

    func model() async -> RoutineEditorModel {
        let model = RoutineEditorModel(environment: fixture.environment, programID: program.id, dayID: day.id)
        await model.load()
        return model
    }

    func saved() async throws -> RoutineDay? {
        try await fixture.programs.program(id: program.id)?.days.first { $0.id == day.id }
    }
}

@MainActor @Test func aMixedDayOpensWithItsStepsReadOnly() async throws {
    let setup = try await MixedRoutineSetup()
    let model = await setup.model()
    #expect(!model.isMissing && model.isMixed)
    #expect(model.estimatedMinutes == MixedRoutineSetup.circuit.estimatedMinutes)
    #expect(model.mixedSteps.map(\.round) == [1, 1, 2, 2])
    #expect(model.mixedSteps.map(\.isFirstOfRound) == [true, false, true, false])
    #expect(model.mixedSteps.map(\.name) == ["Course", "Poussée de traîneau", "Course", "Poussée de traîneau"])
    #expect(model.mixedSteps.map(\.detail) == ["1 km", "50 m · 102 kg", "1 km", "50 m · 102 kg"])
    #expect(Set(model.mixedSteps.map(\.id)).count == 4)
}

@MainActor @Test func savingAMixedDayOnlyChangesItsName() async throws {
    let setup = try await MixedRoutineSetup()
    let model = await setup.model()
    model.rename("  Hyrox du vendredi  ")
    // Exercise edits are not offered for a mixed day; even if the draft changes, saving ignores it.
    model.setSets(4, at: 0)
    model.add([.content(id: "bench-press-barbell")])
    #expect(model.canSave)
    try await model.save()
    let saved = try #require(try await setup.saved())
    #expect(saved.name == "Hyrox du vendredi")
    #expect(saved.mixedCircuit == MixedRoutineSetup.circuit)
    #expect(saved.exercises == setup.day.exercises)
    #expect(!model.hasChanges)
}
