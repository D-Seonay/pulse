import SwiftData

/// Fourth version (M8a): three local models for Apple Health values (`StoredRecoveryReading`,
/// `StoredImportedWorkout`, `StoredImportedBodyMeasurement`); no synced model changes (lightweight migration).
/// Before changing a shared model, freeze its copy in the previous version and add a version:
/// the fingerprint test fails otherwise.
public enum PulseSchemaV4: VersionedSchema {
    public static let versionIdentifier = Schema.Version(4, 0, 0)

    /// The 15 synced models, frozen in V2a: `StoredRunTrack`, added in V5, is not part of it; `StoredProfile`,
    /// which gains the sleep settings in V8, by its frozen copy.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV7.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self, PulseSchemaV14.StoredScheduledDay.self,
        PulseSchemaV8.StoredDailyRecovery.self,
        PulseSchemaV8.StoredCheckIn.self,
        PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self,
        PulseSchemaV10.StoredExerciseSettings.self
    ]

    /// The 6 local models, frozen in V2a: `StoredRunDraft` and `StoredRunHealthSummary`, added in V5, are not part of it.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        PulseSchemaV6.StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}
