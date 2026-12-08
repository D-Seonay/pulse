import SwiftData

/// Dix-huitième version (blocs de programme, #247) : `StoredProgram` gagne le bloc qui l'organise, sa durée en semaines
/// (`blockWeeks`) et son premier lundi en jour civil (`blockStartDayKey`, « 2026-12-14 »), optionnels : un programme existant
/// se relit sans bloc. Sans contrainte d'unicité (migration légère, CloudKit). Avant de modifier un modèle partagé, figer sa
/// copie dans la version précédente et ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV18: VersionedSchema {
    public static let versionIdentifier = Schema.Version(18, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
