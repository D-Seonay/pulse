import Foundation
import PulseDomain
import SwiftData

/// Twenty-first version (training breaks): `StoredProfile` gains `trainingBreaks`, an optional JSON list: a profile from before
/// reads back without any break. No uniqueness constraint (lightweight migration, CloudKit). Before changing a shared model,
/// freeze its copy in the previous version and add a version: the fingerprint test fails otherwise.
public enum PulseSchemaV21: VersionedSchema {
    public static let versionIdentifier = Schema.Version(21, 0, 0)

    /// The 19 synced models, frozen in V22: `StoredRoutineDay`, which gains the mixed circuit in V22, by its frozen copy;
    /// `StoredProgram` and `StoredRoutineExercise`, tied to the day by their relationships, with it. The session and its sets,
    /// which change in V23, by their frozen copies in V22.
    static let syncedModels: [any PersistentModel.Type] = [
        StoredProfile.self, PulseSchemaV21.StoredProgram.self, PulseSchemaV21.StoredRoutineDay.self,
        PulseSchemaV21.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV22.StoredWorkoutSession.self, PulseSchemaV22.StoredWorkoutSet.self,
        StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self, StoredPainEpisode.self
    ]

    /// The 9 local models, frozen in V22.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV21 {
    /// Frozen copy of `StoredProgram` in V21 (unchanged since V18): do not modify.
    @Model
    public final class StoredProgram {
        public var id: UUID = UUID()
        public var name: String = ""
        public var templateID: String?
        public var sessionsPerWeek: Int = 0
        public var weekLayout: Data?
        public var isArchived: Bool = false
        @Relationship(deleteRule: .cascade, inverse: \StoredRoutineDay.program) public var days: [StoredRoutineDay]? = []
        public var blockWeeks: Int?
        public var blockStartDayKey: String?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredRoutineDay` in V21 (unchanged since V12): do not modify.
    @Model
    public final class StoredRoutineDay {
        public var id: UUID = UUID()
        public var order: Int = 0
        public var name: String = ""
        public var kind: String = RoutineDayKind.strength.rawValue
        public var runType: String?
        public var runTargetMinutes: Int?
        public var runTargetKm: Double?
        public var runIntervals: Data?
        public var program: StoredProgram?
        @Relationship(deleteRule: .cascade, inverse: \StoredRoutineExercise.day) public var exercises: [StoredRoutineExercise]? = []
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredRoutineExercise` in V21 (unchanged since V3): do not modify.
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
}
