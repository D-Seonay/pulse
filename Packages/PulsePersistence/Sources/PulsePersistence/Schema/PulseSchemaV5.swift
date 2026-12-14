import SwiftData

/// Cinquième version (V2a, course GPS) : le tracé synchronisé `StoredRunTrack`, et deux modèles locaux, le brouillon
/// `StoredRunDraft` et le résumé cardio `StoredRunHealthSummary` ; aucun modèle existant ne change (migration légère).
/// Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une version :
/// le test d'empreinte échoue sinon.
public enum PulseSchemaV5: VersionedSchema {
    public static let versionIdentifier = Schema.Version(5, 0, 0)

    /// Les 16 modèles synchronisés, figés en V2b : `StoredSessionPhoto`, ajouté en V6, n'en fait pas partie ; `StoredProfile`,
    /// qui gagne les réglages de sommeil en V8, par sa copie figée.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV7.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self, PulseSchemaV14.StoredScheduledDay.self,
        PulseSchemaV8.StoredDailyRecovery.self,
        PulseSchemaV8.StoredCheckIn.self,
        PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self,
        PulseSchemaV10.StoredExerciseSettings.self, PulseSchemaV11.StoredRunTrack.self
    ]

    /// Les 8 modèles locaux, figés en V2b : aucun modèle local n'est ajouté en V6.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        PulseSchemaV6.StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        PulseSchemaV8.StoredRunDraft.self, StoredRunHealthSummary.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}
