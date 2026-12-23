import SwiftData

/// Sixteenth version (weight goal): `StoredProfile` gains the target weight (`targetWeightKg`, in kilograms), optional: an
/// existing profile reads back without a goal. No uniqueness constraint (lightweight migration, CloudKit). Before changing a
/// shared model, freeze its copy in the previous version and add a version: the fingerprint test fails otherwise.
public enum PulseSchemaV16: VersionedSchema {
    public static let versionIdentifier = Schema.Version(16, 0, 0)

    /// The 18 synced models, frozen in V17: V17 adds `StoredPainEpisode` without changing the others;
    /// `StoredProgram`, which gains the block in V18, and its days and exercises by their frozen copy in V17.
    /// `StoredExerciseSettings`, which gains the favorite in V19, by its frozen copy in V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV20.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self, StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// The 9 local models, frozen in V17.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}
