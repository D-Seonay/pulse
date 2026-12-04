import SwiftData

/// Treizième version (apparence) : `StoredProfile` gagne l'apparence choisie (`appearance` : `system`, `light` ou `dark`), avec
/// une valeur par défaut, `light`, qui garde les profils existants sur papier. Sans contrainte d'unicité (migration légère,
/// CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une version : le test
/// d'empreinte échoue sinon.
public enum PulseSchemaV13: VersionedSchema {
    public static let versionIdentifier = Schema.Version(13, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
