import SwiftData

/// Fifth version (V2a, GPS run): the synced track `StoredRunTrack`, and two local models, the draft
/// `StoredRunDraft` and the heart summary `StoredRunHealthSummary`; no existing model changes (lightweight migration).
/// Before changing a shared model, freeze its copy in the previous version and add a version:
/// the fingerprint test fails otherwise.
public enum PulseSchemaV5: VersionedSchema {
    public static let versionIdentifier = Schema.Version(5, 0, 0)

    /// The 16 synced models, frozen in V2b: `StoredSessionPhoto`, added in V6, is not part of it; `StoredProfile`,
    /// which gains the sleep settings in V8, by its frozen copy.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV7.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self, PulseSchemaV14.StoredScheduledDay.self,
        PulseSchemaV8.StoredDailyRecovery.self,
        PulseSchemaV8.StoredCheckIn.self,
        PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self,
        PulseSchemaV10.StoredExerciseSettings.self, PulseSchemaV11.StoredRunTrack.self
    ]

    /// The 8 local models, frozen in V2b: no local model is added in V6.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        PulseSchemaV6.StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        PulseSchemaV8.StoredRunDraft.self, StoredRunHealthSummary.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}
