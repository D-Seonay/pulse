import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V20 store with a profile from before training breaks: opened as V21, the profile stays, reads back without any break,
/// then keeps the break it is given.
@Test func v20StoreOpensAsV21WithoutTrainingBreaks() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let profileID = UUID()
    do {
        let configurations = [
            ModelConfiguration("synced", schema: Schema(PulseSchemaV20.syncedModels), url: directory.appending(path: "synced.store"),
                               cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(PulseSchemaV20.localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ]
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV20.self), configurations: configurations)
        let context = ModelContext(container)
        let profile = PulseSchemaV20.StoredProfile()
        profile.id = profileID
        profile.firstName = "Léa"
        profile.targetWeightKg = 70
        context.insert(profile)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let profiles = SwiftDataProfileRepository(modelContainer: container)
    var profile = try #require(try await profiles.load())
    #expect(profile.id == profileID && profile.firstName == "Léa" && profile.targetWeightKg == 70)
    #expect(profile.trainingBreaks.isEmpty)

    let start = Date(timeIntervalSince1970: 1_798_412_400)
    let pause = TrainingBreak(reason: .illness, firstDay: start, lastDay: start.addingTimeInterval(6 * 86_400), createdAt: start)
    profile.trainingBreaks = [pause]
    try await profiles.save(profile)
    #expect(try await profiles.load()?.trainingBreaks == [pause])
}
