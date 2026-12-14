import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Un magasin V13 avec un complément d'avant la dose selon le poids (#182) : à l'ouverture en V14, le complément reste, se relit
/// en dose fixe avec sa dose, puis accepte un ratio par kilo.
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

/// Ouvre un conteneur sans plan de migration sur `synced.store` et `local.store` de `directory`, pour une version figée.
private func makeFrozenContainer(_ version: any VersionedSchema.Type, synced: [any PersistentModel.Type],
                                 local: [any PersistentModel.Type], in directory: URL) throws -> ModelContainer {
    let configurations = [
        ModelConfiguration("synced", schema: Schema(synced), url: directory.appending(path: "synced.store"), cloudKitDatabase: .none),
        ModelConfiguration("local", schema: Schema(local), url: directory.appending(path: "local.store"), cloudKitDatabase: .none)
    ]
    return try ModelContainer(for: Schema(versionedSchema: version), configurations: configurations)
}
