import SwiftData

/// Douzième version (fractionné guidé) : `StoredRoutineDay` gagne la structure du fractionné (`runIntervals`, JSON) et
/// `StoredRunTrack` les efforts courus (`intervalEfforts`, JSON), pour leur allure. Tous deux optionnels, sans contrainte
/// d'unicité (migration légère, CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version précédente et
/// ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV12: VersionedSchema {
    public static let versionIdentifier = Schema.Version(12, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
