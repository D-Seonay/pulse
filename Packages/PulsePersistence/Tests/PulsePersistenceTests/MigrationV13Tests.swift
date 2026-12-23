import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V12 store with a profile from before the appearance setting: on opening in V13, the profile stays, reads back as light (the paper it
/// had), then accepts another appearance.
@Test func v12StoreOpensAsV13WithALightProfile() async throws {
    let directory = try makeStoreDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let profileID = UUID()
    do {
        let container = try makeFrozenContainer(PulseSchemaV12.self, synced: PulseSchemaV12.syncedModels,
                                                local: PulseSchemaV12.localModels, in: directory)
        let context = ModelContext(container)
        let profile = PulseSchemaV12.StoredProfile()
        profile.id = profileID
        profile.firstName = "Léa"
        profile.theme = Theme.amethyst.rawValue
        context.insert(profile)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let profiles = SwiftDataProfileRepository(modelContainer: container)
    var profile = try #require(try await profiles.load())
    #expect(profile.id == profileID && profile.firstName == "Léa" && profile.theme == .amethyst)
    #expect(profile.appearance == .light)

    profile.appearance = .system
    try await profiles.save(profile)
    #expect(try await profiles.load()?.appearance == .system)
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
