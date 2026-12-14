import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Un magasin V16 avec un profil et ses douleurs permanentes : à l'ouverture en V17, le profil reste tel quel, aucune douleur en
/// cours d'année n'apparaît, puis le dépôt des douleurs accepte un épisode.
@Test func v16StoreOpensAsV17WithoutPainEpisodes() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let profileID = UUID()
    do {
        let container = try makeFrozenContainer(PulseSchemaV16.self, synced: PulseSchemaV16.syncedModels,
                                                local: PulseSchemaV16.localModels, in: directory)
        let context = ModelContext(container)
        context.insert(StoredProfile(UserProfile(id: profileID, firstName: "Léa", targetWeightKg: 70, painAreas: [.knees])))
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let profile = try #require(try await SwiftDataProfileRepository(modelContainer: container).load())
    #expect(profile.id == profileID && profile.firstName == "Léa" && profile.targetWeightKg == 70 && profile.painAreas == [.knees])
    let pains = SwiftDataPainEpisodeRepository(modelContainer: container)
    #expect(try await pains.episodes().isEmpty)

    let episode = PainEpisode(area: .shoulders, intensity: .pain, startedAt: Fixed.t0, createdAt: Fixed.t0, updatedAt: Fixed.t0)
    try await pains.save(episode)
    #expect(try await pains.episodes().map(\.id) == [episode.id])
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
