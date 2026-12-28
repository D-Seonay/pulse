import Foundation
import PulseDomain
import SwiftData

/// Twenty-second version (Hyrox mixed day): `StoredRoutineDay` gains `mixedCircuit`, optional JSON data: a day from before reads
/// back without a circuit. The local model `StoredMixedDraft` keeps the mixed day in progress. No uniqueness constraint on the
/// synced side (lightweight migration, CloudKit). Before changing a shared model, freeze its copy in the previous version and add
/// a version: the fingerprint test fails otherwise.
public enum PulseSchemaV22: VersionedSchema {
    public static let versionIdentifier = Schema.Version(22, 0, 0)

    /// The 19 synced models, frozen in V23: `StoredWorkoutSession`, which gains the activity type in V23, by its frozen copy;
    /// `StoredWorkoutSet`, tied to the session by its relationship, with it.
    static let syncedModels: [any PersistentModel.Type] = [
        StoredProfile.self, StoredProgram.self, StoredRoutineDay.self, StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV22.StoredWorkoutSession.self, PulseSchemaV22.StoredWorkoutSet.self, StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self, StoredPainEpisode.self
    ]

    /// The 10 local models, frozen in V23.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self, StoredMixedDraft.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV22 {
    /// Frozen copy of `StoredWorkoutSession` in V22 (unchanged since V3): do not modify.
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

    /// Frozen copy of `StoredWorkoutSet` in V22 (unchanged since V20): do not modify.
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
        /// Added in V20.
        public var distanceMeters: Double?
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
