import SwiftData

/// Seizième version (objectif de poids) : `StoredProfile` gagne le poids visé (`targetWeightKg`, en kilos), optionnel : un
/// profil existant se relit sans objectif. Sans contrainte d'unicité (migration légère, CloudKit). Avant de modifier un modèle
/// partagé, figer sa copie dans la version précédente et ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV16: VersionedSchema {
    public static let versionIdentifier = Schema.Version(16, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
