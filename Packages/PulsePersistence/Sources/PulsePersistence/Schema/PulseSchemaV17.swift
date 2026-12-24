import Foundation
import PulseDomain
import SwiftData

/// Seventeenth version (pain during the year, #245): the synced model `StoredPainEpisode` (area, intensity, start, last
/// question, healing); no existing model changes (lightweight migration). Fields are optional or have a default value, no
/// uniqueness constraint (CloudKit). Before changing a shared model, freeze its copy in the previous version and add a
/// version: the fingerprint test fails otherwise.
public enum PulseSchemaV17: VersionedSchema {
    public static let versionIdentifier = Schema.Version(17, 0, 0)

    /// The 19 synced models, frozen in V18: `StoredProgram`, which gains the block in V18, by its frozen copy;
    /// `StoredRoutineDay` and `StoredRoutineExercise`, tied to the program by their relationships, with it.
    /// `StoredExerciseSettings`, which gains the favorite in V19, by its frozen copy in V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV20.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self, StoredPainEpisode.self
    ]

    /// The 9 local models, frozen in V18.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV17 {
    /// Frozen copy of `StoredProgram` in V17 (unchanged since V3): do not modify.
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

    /// Frozen copy of `StoredRoutineDay` in V17 (unchanged since V12): do not modify.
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

    /// Frozen copy of `StoredRoutineExercise` in V17 (unchanged since V3): do not modify.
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
