import Foundation
import PulseDomain
import SwiftData

/// Nineteenth version (favorite exercises): `StoredExerciseSettings` gains `isFavorite`, a boolean that is false by default:
/// existing settings read back without a favorite. No uniqueness constraint (lightweight migration, CloudKit). Before
/// changing a shared model, freeze its copy in the previous version and add a version: the fingerprint test fails otherwise.
public enum PulseSchemaV19: VersionedSchema {
    public static let versionIdentifier = Schema.Version(19, 0, 0)

    /// The 19 synced models, frozen in V20: `StoredWorkoutSet`, which gains the distance in V20, by its frozen copy;
    /// `StoredWorkoutSession`, tied to the sets by its relationship, with it. `StoredProgram`, `StoredRoutineDay` and
    /// `StoredRoutineExercise`, which change in V22, by their frozen copies in V21.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV20.StoredProfile.self, PulseSchemaV21.StoredProgram.self, PulseSchemaV21.StoredRoutineDay.self,
        PulseSchemaV21.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self, StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self, StoredPainEpisode.self
    ]

    /// The 9 local models, frozen in V20.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV19 {
    /// Frozen copy of `StoredWorkoutSession` in V19 (unchanged since V3): do not modify.
    @Model
    public final class StoredWorkoutSession {
        public var id: UUID = UUID()
        public var startedAt: Date = Date()
        public var endedAt: Date?
        public var kind: String = SessionKind.strength.rawValue
        public var source: String = SessionSource.pulse.rawValue
        public var status: String = SessionStatus.inProgress.rawValue
        public var programID: UUID?
        public var routineDayID: UUID?
        public var title: String = ""
        public var appliedAdjustments: Data?
        public var refusedAdjustments: Data?
        public var overallRPE: Double?
        public var note: String?
        public var tonnageKg: Double = 0
        public var durationMinutes: Double?
        public var distanceMeters: Double?
        public var averageHeartRate: Double?
        public var estimatedRPE: Double?
        public var healthKitUUID: String?
        public var exerciseNotes: Data?
        @Relationship(deleteRule: .cascade, inverse: \StoredWorkoutSet.session) public var sets: [StoredWorkoutSet]? = []
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredWorkoutSet` in V19 (unchanged since V3): do not modify.
    @Model
    public final class StoredWorkoutSet {
        public var id: UUID = UUID()
        public var order: Int = 0
        public var contentExerciseID: String?
        public var userExerciseID: UUID?
        public var exerciseName: String = ""
        public var setType: String = SetType.working.rawValue
        public var supersetGroup: Int?
        public var plannedWeightKg: Double?
        public var plannedReps: Int?
        public var actualWeightKg: Double?
        public var actualReps: Int?
        public var durationSeconds: Int?
        public var rpe: Double?
        public var restSeconds: Int?
        public var completedAt: Date?
        public var isPersonalRecord: Bool = false
        public var replacedContentExerciseID: String?
        public var replacedUserExerciseID: UUID?
        public var replacementReason: String?
        public var session: StoredWorkoutSession?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
