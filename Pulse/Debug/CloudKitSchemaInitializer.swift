#if DEBUG
import CoreData
import Foundation
import PulsePersistence
import SwiftData

/// Creates the whole CloudKit schema of the synced store in the development environment, as Apple documents it for SwiftData
/// (`NSPersistentCloudKitContainer.initializeCloudKitSchema()`). Without this, a Debug build only creates the types and fields that
/// already received a value on the device, and « Deploy Schema Changes… » would send an incomplete schema to production. Debug only:
/// a Release build syncs with production, where the schema is not initialized.
///
/// The CloudKit container is mounted on a separate temporary store, never on `synced.store` that the active `ModelContainer` opens;
/// the store is removed then erased at the end, even on failure.
enum CloudKitSchemaInitializer {
    enum Failure: Error, CustomStringConvertible {
        case unbuildableModel

        var description: String {
            String(localized: "Le modèle Core Data des données synchronisées n'a pas pu être construit.")
        }
    }

    /// Initializes the schema and returns the number of types created or verified (`CD_…` in the console). Blocking: call it off
    /// the main thread.
    static func run() throws -> Int {
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: PersistenceStack.syncedModels) else {
            throw Failure.unbuildableModel
        }
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CloudKitSchema-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let description = NSPersistentStoreDescription(url: directory.appending(path: "schema.store"))
        description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
            containerIdentifier: PersistenceStack.cloudContainerIdentifier)
        // Loaded right away: the schema is only initialized once the store is open.
        description.shouldAddStoreAsynchronously = false
        let container = NSPersistentCloudKitContainer(name: "PulseCloudKitSchema", managedObjectModel: model)
        container.persistentStoreDescriptions = [description]
        var loadError: (any Error)?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }
        defer {
            for store in container.persistentStoreCoordinator.persistentStores {
                try? container.persistentStoreCoordinator.remove(store)
            }
        }
        try container.initializeCloudKitSchema()
        return model.entities.count
    }
}
#endif
