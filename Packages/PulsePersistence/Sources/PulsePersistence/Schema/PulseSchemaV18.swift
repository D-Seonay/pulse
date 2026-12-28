import Foundation
import SwiftData

/// Eighteenth version (program blocks, #247): `StoredProgram` gains the block that organizes it, its length in weeks
/// (`blockWeeks`) and its first Monday as a civil day (`blockStartDayKey`, « 2026-12-14 »), optional: an existing program
/// reads back without a block. No uniqueness constraint (lightweight migration, CloudKit). Before changing a shared model,
/// freeze its copy in the previous version and add a version: the fingerprint test fails otherwise.
public enum PulseSchemaV18: VersionedSchema {
    public static let versionIdentifier = Schema.Version(18, 0, 0)

    /// The 19 synced models, frozen in V19: `StoredExerciseSettings`, which gains the favorite in V19, by its frozen copy.
    /// `StoredProgram`, `StoredRoutineDay` and `StoredRoutineExercise`, which change in V22, by their frozen copies in V21.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV20.StoredProfile.self, PulseSchemaV21.StoredProgram.self, PulseSchemaV21.StoredRoutineDay.self,
        PulseSchemaV21.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self,
        StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self,
        PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self, StoredSessionPhoto.self, StoredJournalEntry.self,
        StoredPainEpisode.self
    ]

    /// The 9 local models, frozen in V19.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV18 {
    /// Frozen copy of `StoredExerciseSettings` in V18 (unchanged since V11): do not modify.
    @Model
    public final class StoredExerciseSettings {
        public var id: UUID = UUID()
        public var contentExerciseID: String?
        public var userExerciseID: UUID?
        public var incrementKg: Double?
        public var warmupSetCount: Int?
        public var barType: String?
        public var rpeEnabled: Bool = true
        public var progressionEnabled: Bool = true
        public var goalWeightKg: Double?
        public var goalReps: Int?
        public var goalSetAt: Date?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
