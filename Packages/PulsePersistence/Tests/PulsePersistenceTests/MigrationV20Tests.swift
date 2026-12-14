import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A V19 store with a finished treadmill set: opened as V20, the set keeps its duration and has no distance; a set saved
/// afterwards keeps its distance.
@Test func v19StoreOpensAsV20KeepingSetsAndAcceptsADistance() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let sessionID = UUID()
    do {
        let configurations = [
            ModelConfiguration("synced", schema: Schema(PulseSchemaV19.syncedModels), url: directory.appending(path: "synced.store"),
                               cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(PulseSchemaV19.localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ]
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV19.self), configurations: configurations)
        let context = ModelContext(container)
        let session = PulseSchemaV19.StoredWorkoutSession()
        session.id = sessionID
        session.status = SessionStatus.completed.rawValue
        session.endedAt = Date(timeIntervalSince1970: 1_800_000_000)
        session.startedAt = Date(timeIntervalSince1970: 1_799_998_000)
        session.title = "Cardio"
        let set = PulseSchemaV19.StoredWorkoutSet()
        set.contentExerciseID = "treadmill"
        set.exerciseName = "Tapis de course"
        set.durationSeconds = 1_200
        set.completedAt = session.endedAt
        set.session = session
        context.insert(session)
        context.insert(set)
        try context.save()
    }

    let container = try PersistenceStack.makeContainer(directory: directory)
    let repository = SwiftDataWorkoutRepository(modelContainer: container)
    var session = try #require(try await repository.session(id: sessionID))
    let old = try #require(session.sets.first)
    #expect(old.durationSeconds == 1_200 && old.distanceMeters == nil)

    session.sets[0].distanceMeters = 3_200
    try await repository.save(session)
    #expect(try await repository.session(id: sessionID)?.sets.first?.distanceMeters == 3_200)
}
