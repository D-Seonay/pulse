import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V15 store with a profile from before the weight goal: on opening in V16, the profile stays, reads back with no goal,
/// then accepts a target weight.
@Test func v15StoreOpensAsV16WithoutATargetWeight() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let profileID = UUID()
    do {
        let container = try makeFrozenContainer(PulseSchemaV15.self, synced: PulseSchemaV15.syncedModels,
                                                local: PulseSchemaV15.localModels, in: directory)
        let context = ModelContext(container)
        let profile = PulseSchemaV15.StoredProfile()
        profile.id = profileID
        profile.firstName = "Léa"
        profile.weightKg = 78.4
        profile.appearance = Appearance.dark.rawValue
        context.insert(profile)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let profiles = SwiftDataProfileRepository(modelContainer: container)
    var profile = try #require(try await profiles.load())
    #expect(profile.id == profileID && profile.firstName == "Léa" && profile.weightKg == 78.4 && profile.appearance == .dark)
    #expect(profile.targetWeightKg == nil)

    profile.targetWeightKg = 74.5
    try await profiles.save(profile)
    #expect(try await profiles.load()?.targetWeightKg == 74.5)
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
