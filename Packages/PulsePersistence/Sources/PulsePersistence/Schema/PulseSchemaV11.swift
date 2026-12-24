import Foundation
import PulseDomain
import SwiftData

/// Eleventh version (per-exercise settings, trend): `StoredProfile` gains the weights of the women's, EZ and trap bars and
/// the lifting experience with its entry date; `StoredExerciseSettings` gains the chosen bar, the active RPE and
/// progression, and the long-term target. All optional or with a default value, no uniqueness constraint (lightweight
/// migration, CloudKit). Before changing a shared model, freeze its copy in the previous version and add a version: the
/// fingerprint test fails otherwise.
public enum PulseSchemaV11: VersionedSchema {
    public static let versionIdentifier = Schema.Version(11, 0, 0)

    /// The 18 synced models, frozen in V12: `StoredRoutineDay` (guided intervals) and `StoredRunTrack` (intervals efforts),
    /// which change in V12, by their frozen copy; `StoredProgram` and `StoredRoutineExercise`, tied to the day by their
    /// relationships, with them. `StoredProfile`, which changes in V13, by its frozen copy in V12.
    /// `StoredExerciseSettings`, which gains the favorite in V19, by its frozen copy in V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV12.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self,
        StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self,
        PulseSchemaV18.StoredExerciseSettings.self, PulseSchemaV11.StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// The 9 local models, frozen in V12.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV11 {
    /// Frozen copy of `StoredProgram` in V11 (unchanged since V3): do not modify.
    @Model
    public final class StoredProgram {
        public var id: UUID = UUID()
        public var name: String = ""
        public var templateID: String?
        public var sessionsPerWeek: Int = 0
        public var weekLayout: Data?
        public var isArchived: Bool = false
        @Relationship(deleteRule: .cascade, inverse: \StoredRoutineDay.program) public var days: [StoredRoutineDay]? = []
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredRoutineDay` in V11 (unchanged since V3): do not modify.
    @Model
    public final class StoredRoutineDay {
        public var id: UUID = UUID()
        public var order: Int = 0
        public var name: String = ""
        public var kind: String = RoutineDayKind.strength.rawValue
        public var runType: String?
        public var runTargetMinutes: Int?
        public var runTargetKm: Double?
        public var program: StoredProgram?
        @Relationship(deleteRule: .cascade, inverse: \StoredRoutineExercise.day) public var exercises: [StoredRoutineExercise]? = []
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredRoutineExercise` in V11 (unchanged since V3): do not modify.
    @Model
    public final class StoredRoutineExercise {
        public var id: UUID = UUID()
        public var order: Int = 0
        public var contentExerciseID: String?
        public var userExerciseID: UUID?
        public var sets: Int = 3
        public var repsMin: Int = 8
        public var repsMax: Int = 12
        public var targetRPE: Double = 8
        public var restSeconds: Int = 90
        public var supersetGroup: Int?
        public var setTargets: Data?
        public var day: StoredRoutineDay?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredRunTrack` in V11 (unchanged since V5): do not modify.
    @Model
    public final class StoredRunTrack {
        public var id: UUID = UUID()
        @Attribute(.externalStorage) public var points: Data?
        public var splits: Data?
        public var elevationGainMeters: Double?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
