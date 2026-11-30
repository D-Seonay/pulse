import SwiftData

/// Dixième version (journal) : le modèle synchronisé `StoredJournalEntry`, une entrée par jour civil (tags du soir et note) ;
/// aucun modèle existant ne change (migration légère). Pas de contrainte d'unicité : CloudKit les refuse.
/// Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une version :
/// le test d'empreinte échoue sinon.
public enum PulseSchemaV10: VersionedSchema {
    public static let versionIdentifier = Schema.Version(10, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
