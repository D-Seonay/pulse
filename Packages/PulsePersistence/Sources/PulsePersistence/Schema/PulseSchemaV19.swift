import SwiftData

/// Dix-neuvième version (exercices favoris) : `StoredExerciseSettings` gagne `isFavorite`, un booléen faux par défaut : les
/// réglages existants se relisent sans favori. Sans contrainte d'unicité (migration légère, CloudKit). Avant de modifier un
/// modèle partagé, figer sa copie dans la version précédente et ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV19: VersionedSchema {
    public static let versionIdentifier = Schema.Version(19, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
