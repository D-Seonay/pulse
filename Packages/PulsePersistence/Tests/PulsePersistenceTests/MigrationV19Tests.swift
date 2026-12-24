import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V18 store with the settings of an exercise: on opening in V19, they stay, with no favorite, then the exercise becomes a
/// favorite and reads it back.
@Test func v18StoreOpensAsV19KeepingSettingsAndAcceptsAFavorite() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let bench = ExerciseReference.content(id: "bench-press-barbell")
    do {
        let configurations = [
            ModelConfiguration("synced", schema: Schema(PulseSchemaV18.syncedModels), url: directory.appending(path: "synced.store"),
                               cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(PulseSchemaV18.localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ]
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV18.self), configurations: configurations)
        let context = ModelContext(container)
        let settings = PulseSchemaV18.StoredExerciseSettings()
        settings.contentExerciseID = "bench-press-barbell"
        settings.incrementKg = 1.25
        settings.rpeEnabled = false
        context.insert(settings)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let repository = SwiftDataExerciseSettingsRepository(modelContainer: container)
    var settings = try #require(try await repository.settings(for: bench))
    #expect(settings.incrementKg == 1.25 && !settings.rpeEnabled && !settings.isFavorite)

    settings.isFavorite = true
    try await repository.save(settings)
    #expect(try await repository.settings(for: bench)?.isFavorite == true)
}
