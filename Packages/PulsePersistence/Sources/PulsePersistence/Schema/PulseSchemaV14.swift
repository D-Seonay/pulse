import SwiftData

/// Quatorzième version (dose selon le poids, #182) : `StoredSupplement` gagne le ratio par kilo saisi par l'utilisateur
/// (`dosePerKg`), optionnel : un complément existant se relit en dose fixe. Sans contrainte d'unicité (migration légère,
/// CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une version : le test
/// d'empreinte échoue sinon.
public enum PulseSchemaV14: VersionedSchema {
    public static let versionIdentifier = Schema.Version(14, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
