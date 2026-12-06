import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Un magasin qui refuse d'enregistrer : créé sur disque, puis rouvert en lecture seule ; chaque `save()` y lève.
private func readOnlyContainer() throws -> ModelContainer {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    _ = try PersistenceStack.makeContainer(directory: directory)
    return try ModelContainer(for: Schema(versionedSchema: PulseSchemaV14.self), configurations: [
        ModelConfiguration("synced", schema: Schema(PersistenceStack.syncedModels), url: directory.appending(path: "synced.store"),
                           allowsSave: false, cloudKitDatabase: .none),
        ModelConfiguration("local", schema: Schema(PersistenceStack.localModels), url: directory.appending(path: "local.store"),
                           allowsSave: false, cloudKitDatabase: .none)
    ])
}

/// `saveOrRollback` (#216) : l'erreur remonte toujours, et le changement refusé ne reste pas dans le contexte, où il partirait
/// avec l'enregistrement suivant.
@Test func saveOrRollbackRethrowsAndDropsTheRefusedChange() throws {
    let context = ModelContext(try readOnlyContainer())
    context.insert(StoredWorkoutSession(Sample.session(sets: 2)))
    #expect(context.hasChanges)
    #expect(throws: (any Error).self) { try context.saveOrRollback() }
    #expect(!context.hasChanges)
    #expect(try context.fetch(FetchDescriptor<StoredWorkoutSession>()).isEmpty)
}

/// Un enregistrement réussi garde le changement.
@Test func saveOrRollbackKeepsASavedChange() throws {
    let context = ModelContext(try TestContainer.make())
    context.insert(StoredWorkoutSession(Sample.session(sets: 2)))
    try context.saveOrRollback()
    #expect(try ModelContext(context.container).fetch(FetchDescriptor<StoredWorkoutSession>()).count == 1)
}

/// Dans un dépôt : la séance refusée lève à l'appelant et ne se relit plus comme si elle était enregistrée.
@Test func aRefusedSessionIsReportedAndNotLeftPending() async throws {
    let repo = SwiftDataWorkoutRepository(modelContainer: try readOnlyContainer())
    let session = Sample.session(sets: 3)
    await #expect(throws: (any Error).self) { try await repo.save(session) }
    #expect(try await repo.session(id: session.id) == nil)
    #expect(try await repo.sessions(from: .distantPast, to: .distantFuture).isEmpty)
}

/// De même pour un complément et sa prise, une ligne de la semaine datée et un profil.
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
