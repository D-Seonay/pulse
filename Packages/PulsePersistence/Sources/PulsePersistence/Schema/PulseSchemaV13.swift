import Foundation
import PulseDomain
import SwiftData

/// Thirteenth version (appearance): `StoredProfile` gains the chosen appearance (`appearance`: `system`, `light` or `dark`), with
/// a default value, `light`, that keeps existing profiles on paper. No uniqueness constraint (lightweight migration, CloudKit).
/// Before changing a shared model, freeze its copy in the previous version and add a version: the fingerprint test fails
/// otherwise.
public enum PulseSchemaV13: VersionedSchema {
    public static let versionIdentifier = Schema.Version(13, 0, 0)

    /// The 18 synced models, frozen in V14: `StoredSupplement`, which gains the per-kilo ratio in V14, by its frozen copy.
    /// `StoredProgram`, which gains the block in V18, and its days and exercises by their frozen copy in V17.
    /// `StoredExerciseSettings`, which gains the favorite in V19, by its frozen copy in V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV15.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// The 9 local models, frozen in V14.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV13 {
    /// Frozen copy of `StoredSupplement` in V13 (unchanged since V1): do not modify.
    @Model
    public final class StoredSupplement {
        public var id: UUID = UUID()
        public var name: String = ""
        public var form: String = SupplementForm.powder.rawValue
        public var dose: Double = 0
        public var unit: String = DoseUnit.gram.rawValue
        public var timing: String = SupplementTiming.fixedTime.rawValue
        public var timeOfDayMinutes: Int?
        public var days: String = SupplementDays.everyDay.rawValue
        public var customWeekdays: Data?
        public var stockDoses: Double?
        public var lowStockThreshold: Double?
        public var reminderEnabled: Bool = false
        public var healthKitType: String?
        public var isArchived: Bool = false
        public var order: Int = 0
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
