import SwiftData

/// Ninth version (civil days, draft in chunks): `StoredDailyRecovery` and `StoredCheckIn`, synced, and
/// `StoredRecoveryReading`, local, gain `dayKey` (« 2026-11-27 »), optional; `StoredRunDraft`, local, gains the chunk format
/// and its counters, with a default value; `StoredRunDraftChunk`, local, carries the added points (lightweight migration).
/// The keys of existing rows are filled in, and duplicates for the same day removed, by `DayKeyRepair` when the store opens.
/// Before changing a shared model, freeze its copy in the previous version and add a version:
/// the fingerprint test fails otherwise.
public enum PulseSchemaV9: VersionedSchema {
    public static let versionIdentifier = Schema.Version(9, 0, 0)

    /// The 17 synced models, frozen in V10: `StoredJournalEntry`, added in V10, is not part of it; `StoredProfile`
    /// and `StoredExerciseSettings`, which change in V11, by their frozen copy in V10.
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

    /// The 9 local models, frozen in V10.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}
