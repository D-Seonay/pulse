import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// A store that refuses to save: created on disk, then reopened read-only; each `save()` throws there.
private func readOnlyContainer() throws -> ModelContainer {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    _ = try PersistenceStack.makeContainer(directory: directory)
    return try ModelContainer(for: Schema(versionedSchema: PulseSchemaV21.self), configurations: [
        ModelConfiguration("synced", schema: Schema(PersistenceStack.syncedModels), url: directory.appending(path: "synced.store"),
                           allowsSave: false, cloudKitDatabase: .none),
        ModelConfiguration("local", schema: Schema(PersistenceStack.localModels), url: directory.appending(path: "local.store"),
                           allowsSave: false, cloudKitDatabase: .none)
    ])
}

/// `saveOrRollback` (#216): the error always propagates, and the refused change does not stay in the context, where it would go
/// with the next save.
@Test func saveOrRollbackRethrowsAndDropsTheRefusedChange() throws {
    let context = ModelContext(try readOnlyContainer())
    context.insert(StoredWorkoutSession(Sample.session(sets: 2)))
    #expect(context.hasChanges)
    #expect(throws: (any Error).self) { try context.saveOrRollback() }
    #expect(!context.hasChanges)
    #expect(try context.fetch(FetchDescriptor<StoredWorkoutSession>()).isEmpty)
}

/// A successful save keeps the change.
@Test func saveOrRollbackKeepsASavedChange() throws {
    let context = ModelContext(try TestContainer.make())
    context.insert(StoredWorkoutSession(Sample.session(sets: 2)))
    try context.saveOrRollback()
    #expect(try ModelContext(context.container).fetch(FetchDescriptor<StoredWorkoutSession>()).count == 1)
}

/// In a repository: the refused session throws to the caller and no longer reads back as if it were saved.
@Test func aRefusedSessionIsReportedAndNotLeftPending() async throws {
    let repo = SwiftDataWorkoutRepository(modelContainer: try readOnlyContainer())
    let session = Sample.session(sets: 3)
    await #expect(throws: (any Error).self) { try await repo.save(session) }
    #expect(try await repo.session(id: session.id) == nil)
    #expect(try await repo.sessions(from: .distantPast, to: .distantFuture).isEmpty)
}

/// Same for a supplement and its intake.
@Test func otherRepositoriesReportARefusedSaveAndDropIt() async throws {
    let container = try readOnlyContainer()
    let supplements = SwiftDataSupplementRepository(modelContainer: container)
    let supplement = Sample.supplement()
    await #expect(throws: (any Error).self) { try await supplements.save(supplement) }
    #expect(try await supplements.supplements(includeArchived: true).isEmpty)
    let intake = Sample.intake(supplementID: supplement.id)
    await #expect(throws: (any Error).self) { try await supplements.save(intake) }
    #expect(try await supplements.intakes(from: .distantPast, to: .distantFuture).isEmpty)
}
