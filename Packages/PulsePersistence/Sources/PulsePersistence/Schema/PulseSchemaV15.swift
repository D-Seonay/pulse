import SwiftData

/// Quinzième version (semaine datée par jour civil, #210) : `StoredScheduledDay`, synchronisé, gagne `dayKey` et
/// `movedFromDayKey` (« 2026-11-27 »), optionnelles : la séance placée, déplacée ou validée reste sur son jour après un
/// changement de fuseau, comme les scores et les check-ins depuis la V9. Sans contrainte d'unicité (migration légère, CloudKit).
/// Les clés des lignes existantes sont remplies, et les doublons d'un même jour et d'un même programme retirés, par
/// `DayKeyRepair` à l'ouverture du magasin. Avant de modifier un modèle partagé, figer sa copie dans la version précédente et
/// ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV15: VersionedSchema {
    public static let versionIdentifier = Schema.Version(15, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
