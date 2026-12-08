import SwiftData

/// Dix-septième version (douleurs en cours d'année, #245) : le modèle synchronisé `StoredPainEpisode` (zone, intensité, début,
/// dernière question, guérison) ; aucun modèle existant ne change (migration légère). Champs optionnels ou pourvus d'une valeur
/// par défaut, sans contrainte d'unicité (CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version
/// précédente et ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV17: VersionedSchema {
    public static let versionIdentifier = Schema.Version(17, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
