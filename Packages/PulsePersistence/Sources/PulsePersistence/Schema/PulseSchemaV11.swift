import SwiftData

/// Onzième version (réglages par exercice, tendance) : `StoredProfile` gagne les poids des barres femme, EZ et trap bar et
/// l'ancienneté en musculation avec sa date de saisie ; `StoredExerciseSettings` gagne la barre retenue, le RPE et la
/// progression actifs et l'objectif à long terme. Tous optionnels ou avec valeur par défaut, sans contrainte d'unicité
/// (migration légère, CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une
/// version : le test d'empreinte échoue sinon.
public enum PulseSchemaV11: VersionedSchema {
    public static let versionIdentifier = Schema.Version(11, 0, 0)

    public static var models: [any PersistentModel.Type] {
        PersistenceStack.syncedModels + PersistenceStack.localModels
    }
}
