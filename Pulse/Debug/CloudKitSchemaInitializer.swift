#if DEBUG
import CoreData
import Foundation
import PulsePersistence
import SwiftData

/// Crée tout le schéma CloudKit du magasin synchronisé dans l'environnement de développement, comme Apple le documente pour
/// SwiftData (`NSPersistentCloudKitContainer.initializeCloudKitSchema()`). Sans cela, un build Debug ne crée que les types et
/// les champs qui ont déjà reçu une valeur sur l'appareil, et « Deploy Schema Changes… » enverrait en production un schéma
/// incomplet. Debug seulement : un build Release synchronise avec la production, où le schéma ne s'initialise pas.
///
/// Le conteneur CloudKit est monté sur un magasin temporaire à part, jamais sur `synced.store` qu'ouvre le `ModelContainer`
/// actif ; le magasin est retiré puis effacé à la fin, même en cas d'échec.
enum CloudKitSchemaInitializer {
    enum Failure: Error, CustomStringConvertible {
        case unbuildableModel

        var description: String {
            String(localized: "Le modèle Core Data des données synchronisées n'a pas pu être construit.")
        }
    }

    /// Initialise le schéma et rend le nombre de types créés ou vérifiés (`CD_…` dans la console). Bloquant : à appeler hors
    /// du fil principal.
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
        // Chargé tout de suite : le schéma ne s'initialise qu'une fois le magasin ouvert.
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
