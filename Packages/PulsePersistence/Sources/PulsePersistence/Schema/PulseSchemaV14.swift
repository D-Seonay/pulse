import Foundation
import PulseDomain
import SwiftData

/// Fourteenth version (dose by weight, #182): `StoredSupplement` gains the per-kilo ratio entered by the user (`dosePerKg`),
/// optional: an existing supplement reads back as a fixed dose. No uniqueness constraint (lightweight migration, CloudKit).
/// Before changing a shared model, freeze its copy in the previous version and add a version: the fingerprint test fails
/// otherwise.
public enum PulseSchemaV14: VersionedSchema {
    public static let versionIdentifier = Schema.Version(14, 0, 0)

    /// The 18 synced models, frozen in V15: `StoredScheduledDay`, which gains its civil day keys in V15, by its frozen
    /// copy.
    /// `StoredProgram`, which gains the block in V18, and its days and exercises by their frozen copy in V17.
    /// `StoredExerciseSettings`, which gains the favorite in V19, by its frozen copy in V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV15.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// The 9 local models, frozen in V15.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV14 {
    /// Frozen copy of `StoredScheduledDay` in V14 (unchanged since V1): do not modify.
    @Model
    public final class StoredScheduledDay {
        public var id: UUID = UUID()
        public var date: Date = Date()
        public var programID: UUID?
        public var routineDayID: UUID?
        public var title: String = ""
        public var kind: String = ScheduledDayKind.strength.rawValue
        public var status: String = ScheduledDayStatus.planned.rawValue
        public var movedFromDate: Date?
        public var moveReason: String?
        public var moveReasonText: String?
        public var validatedManually: Bool = false
        public var sessionID: UUID?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
