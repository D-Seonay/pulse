import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V13 store with a supplement from before dose by weight (#182): on opening in V14, the supplement stays, reads back
/// as a fixed dose with its dose, then accepts a per-kilo ratio.
@Test func v13StoreOpensAsV14WithAFixedDoseSupplement() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let supplementID = UUID()
    do {
        let container = try makeFrozenContainer(PulseSchemaV13.self, synced: PulseSchemaV13.syncedModels,
                                                local: PulseSchemaV13.localModels, in: directory)
        let context = ModelContext(container)
        let supplement = PulseSchemaV13.StoredSupplement()
        supplement.id = supplementID
        supplement.name = "Créatine"
        supplement.dose = 5
        supplement.unit = DoseUnit.gram.rawValue
        supplement.stockDoses = 60
        context.insert(supplement)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let repository = SwiftDataSupplementRepository(modelContainer: container)
    var supplement = try #require(try await repository.supplements(includeArchived: true).first)
    #expect(supplement.id == supplementID && supplement.name == "Créatine" && supplement.stockDoses == 60)
    #expect(supplement.dose == 5 && supplement.unit == .gram)
    #expect(supplement.dosePerKg == nil && supplement.doseMode == .fixed)

    supplement.doseMode = .perKg(ratio: 0.1)
    supplement.dose = 7.5
    try await repository.save(supplement)
    let reread = try #require(try await repository.supplements(includeArchived: true).first)
    #expect(reread.doseMode == .perKg(ratio: 0.1) && reread.dose == 7.5)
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
