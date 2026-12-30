import SwiftData

/// The other V22, from the activities branch: `StoredWorkoutSession` gains `activityType` over V21, without the mixed circuit
/// or the mixed draft. TestFlight builds of that branch wrote it on the maintainer's iPhone (26 to 28 December 2026) before the
/// Hyrox merge renumbered activities to V23. It shares number 22 with the circuit, so `PulseMigrationPlan` cannot list it:
/// `OtherV22Repair` migrates such a store to V23 before the app opens it. Do not modify.
public enum PulseSchemaV22Activities: VersionedSchema {
    public static let versionIdentifier = Schema.Version(22, 1, 0)

    /// V21's synced models, with the session and its sets as they are in V23 (the activity type).
    static let syncedModels: [any PersistentModel.Type] = [
        StoredProfile.self, PulseSchemaV21.StoredProgram.self, PulseSchemaV21.StoredRoutineDay.self,
        PulseSchemaV21.StoredRoutineExercise.self, StoredUserExercise.self,
        StoredWorkoutSession.self, StoredWorkoutSet.self,
        StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self, StoredPainEpisode.self
    ]

    /// V21's local models: the mixed draft did not exist on that branch.
    static let localModels: [any PersistentModel.Type] = PulseSchemaV21.localModels

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}
