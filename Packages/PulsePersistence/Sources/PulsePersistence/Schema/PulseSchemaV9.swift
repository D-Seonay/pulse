import SwiftData

/// Neuvième version (jours civils, brouillon en paquets) : `StoredDailyRecovery` et `StoredCheckIn`, synchronisés, et
/// `StoredRecoveryReading`, local, gagnent `dayKey` (« 2026-11-27 »), optionnelle ; `StoredRunDraft`, local, gagne le format en
/// paquets et ses compteurs, avec valeur par défaut ; `StoredRunDraftChunk`, local, porte les points ajoutés (migration légère).
/// Les clés des lignes existantes sont remplies, et les doublons d'un même jour retirés, par `DayKeyRepair` à l'ouverture du magasin.
/// Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une version :
/// le test d'empreinte échoue sinon.
public enum PulseSchemaV9: VersionedSchema {
    public static let versionIdentifier = Schema.Version(9, 0, 0)

    /// Les 17 modèles synchronisés, figés en V10 : `StoredJournalEntry`, ajouté en V10, n'en fait pas partie ; `StoredProfile`
    /// et `StoredExerciseSettings`, qui changent en V11, par leur copie figée en V10.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV10.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        StoredDailyRecovery.self,
        StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self,
        StoredPersonalRecord.self,
        PulseSchemaV10.StoredExerciseSettings.self, PulseSchemaV11.StoredRunTrack.self, StoredSessionPhoto.self
    ]

    /// Les 9 modèles locaux, figés en V10.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}
