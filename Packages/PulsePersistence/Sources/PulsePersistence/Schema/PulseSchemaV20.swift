import SwiftData

/// Vingtième version (distance du cardio) : `StoredWorkoutSet` gagne `distanceMeters`, un réel optionnel : les séries
/// existantes se relisent sans distance. Sans contrainte d'unicité (migration légère, CloudKit). Avant de modifier un modèle
/// partagé, figer sa copie dans la version précédente et ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV20: VersionedSchema {
    public static let versionIdentifier = Schema.Version(20, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
