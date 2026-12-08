import SwiftData

/// Seizième version (objectif de poids) : `StoredProfile` gagne le poids visé (`targetWeightKg`, en kilos), optionnel : un
/// profil existant se relit sans objectif. Sans contrainte d'unicité (migration légère, CloudKit). Avant de modifier un modèle
/// partagé, figer sa copie dans la version précédente et ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV16: VersionedSchema {
    public static let versionIdentifier = Schema.Version(16, 0, 0)

    /// Les 18 modèles synchronisés, figés en V17 : la V17 ajoute `StoredPainEpisode` sans changer les autres.
    static let syncedModels: [any PersistentModel.Type] = [
        StoredProfile.self, StoredProgram.self, StoredRoutineDay.self, StoredRoutineExercise.self,
        StoredUserExercise.self, StoredWorkoutSession.self, StoredWorkoutSet.self, StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// Les 9 modèles locaux, figés en V17.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}
