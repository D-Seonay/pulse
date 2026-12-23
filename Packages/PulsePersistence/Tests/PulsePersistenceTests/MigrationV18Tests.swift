import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V17 store with a program and its days: on opening in V18, everything stays, with no block, then the program accepts a
/// block and reads it back (#247).
@Test func v17StoreOpensAsV18KeepingProgramsAndAcceptsABlock() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let programID = UUID()
    let dayID = UUID()
    do {
        let container = try makeFrozenContainer(PulseSchemaV17.self, synced: PulseSchemaV17.syncedModels,
                                                local: PulseSchemaV17.localModels, in: directory)
        let context = ModelContext(container)
        let program = PulseSchemaV17.StoredProgram()
        program.id = programID
        program.name = "Force"
        program.sessionsPerWeek = 3
        context.insert(program)
        let day = PulseSchemaV17.StoredRoutineDay()
        day.id = dayID
        day.name = "Haut du corps"
        day.program = program
        context.insert(day)
        let exercise = PulseSchemaV17.StoredRoutineExercise()
        exercise.contentExerciseID = "bench-press-barbell"
        exercise.sets = 4
        exercise.day = day
        context.insert(exercise)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let programs = SwiftDataProgramRepository(modelContainer: container)
    var program = try #require(try await programs.program(id: programID))
    #expect(program.name == "Force" && program.block == nil)
    #expect(program.days.map(\.id) == [dayID] && program.days.first?.exercises.first?.sets == 4)

    program.block = TrainingBlock(weeks: 6, startDayKey: "2026-12-14")
    try await programs.save(program)
    #expect(try await programs.program(id: programID)?.block == TrainingBlock(weeks: 6, startDayKey: "2026-12-14"))
    program.block = nil
    try await programs.save(program)
    #expect(try await programs.program(id: programID)?.block == nil)
}

private func makeStoreDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// Opens a container with no migration plan on `synced.store` and `local.store` of `directory`, for a frozen version.
private func makeFrozenContainer(_ version: any VersionedSchema.Type, synced: [any PersistentModel.Type],
                                 local: [any PersistentModel.Type], in directory: URL) throws -> ModelContainer {
    let configurations = [
        ModelConfiguration("synced", schema: Schema(synced), url: directory.appending(path: "synced.store"), cloudKitDatabase: .none),
        ModelConfiguration("local", schema: Schema(local), url: directory.appending(path: "local.store"), cloudKitDatabase: .none)
    ]
    return try ModelContainer(for: Schema(versionedSchema: version), configurations: configurations)
}
