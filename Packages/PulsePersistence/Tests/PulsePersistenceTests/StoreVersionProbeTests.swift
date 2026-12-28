import Foundation
@testable import PulsePersistence
import SwiftData
import Testing

/// A store of the current version, or of an older one the plan migrates, is known; a store written by a newer build (here:
/// the current one, read by a plan that stops a version earlier) is not. V21 only changed a synced model: the `local.store`
/// of the same build stays known to the older plan, which is why the app checks both files.
@Test func aStoreOfTheCurrentVersionIsKnown() throws {
    let directory = try makeProbeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    do { _ = try PersistenceStack.makeContainer(directory: directory) }

    #expect(!StoreVersionProbe.hasUnknownVersion(storeAt: directory.appending(path: "synced.store")))
    #expect(!StoreVersionProbe.hasUnknownVersion(storeAt: directory.appending(path: "local.store")))
}

@Test func anOlderStoreIsKnown() throws {
    let directory = try makeProbeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    do {
        let configurations = [
            ModelConfiguration("synced", schema: Schema(PulseSchemaV20.syncedModels), url: directory.appending(path: "synced.store"),
                               cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(PulseSchemaV20.localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ]
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV20.self), configurations: configurations)
        let context = ModelContext(container)
        context.insert(PulseSchemaV20.StoredProfile())
        try context.save()
    }

    #expect(!StoreVersionProbe.hasUnknownVersion(storeAt: directory.appending(path: "synced.store")))
}

@Test func aStoreOfANewerBuildIsUnknown() throws {
    let directory = try makeProbeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    do { _ = try PersistenceStack.makeContainer(directory: directory) }
    let olderBuild = Array(PulseMigrationPlan.schemas.dropLast())

    #expect(StoreVersionProbe.hasUnknownVersion(storeAt: directory.appending(path: "synced.store"), schemas: olderBuild))
}

@Test func aMissingStoreIsNotUnknown() {
    let missing = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/synced.store")
    #expect(!StoreVersionProbe.hasUnknownVersion(storeAt: missing))
}

private func makeProbeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}
