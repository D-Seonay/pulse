import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V21 store with a program from before mixed days: opened as V22, the day stays, reads back without a circuit, then keeps
/// the circuit it is given.
@Test func v21StoreOpensAsV22WithoutMixedCircuit() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let programID = UUID()
    let dayID = UUID()
    do {
        let configurations = [
            ModelConfiguration("synced", schema: Schema(PulseSchemaV21.syncedModels), url: directory.appending(path: "synced.store"),
                               cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(PulseSchemaV21.localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ]
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV21.self), configurations: configurations)
        let context = ModelContext(container)
        let program = PulseSchemaV21.StoredProgram()
        program.id = programID
        program.name = "Hybride"
        program.weekLayout = try JSONEncoder().encode([UUID?](repeating: nil, count: 7))
        let day = PulseSchemaV21.StoredRoutineDay()
        day.id = dayID
        day.name = "Jour 1"
        day.program = program
        context.insert(program)
        context.insert(day)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let programs = SwiftDataProgramRepository(modelContainer: container)
    var program = try #require(try await programs.program(id: programID))
    #expect(program.name == "Hybride" && program.days.map(\.id) == [dayID])
    #expect(program.days[0].mixedCircuit == nil)

    let circuit = MixedCircuit(rounds: 3, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1_000)),
                                                  MixedStep(exerciseID: "burpee-broad-jump", target: .reps(20))])
    program.days[0].mixedCircuit = circuit
    try await programs.save(program)
    #expect(try await programs.program(id: programID)?.days[0].mixedCircuit == circuit)
}
