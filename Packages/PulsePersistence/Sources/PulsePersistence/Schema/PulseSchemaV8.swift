import Foundation
import PulseDomain
import SwiftData

/// Eighth version (sleep goal): `StoredProfile`, synced, gains the sleep goal, the wake-up times
/// on weekdays and weekends and the bedtime reminder, optional or with a default value (lightweight migration).
/// Before changing a shared model, freeze its copy in the previous version and add a version:
/// the fingerprint test fails otherwise.
public enum PulseSchemaV8: VersionedSchema {
    public static let versionIdentifier = Schema.Version(8, 0, 0)

    /// The 17 synced models, frozen in V9: `StoredDailyRecovery` and `StoredCheckIn`, which gain their civil day key
    /// in V9, by their frozen copy.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV10.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        PulseSchemaV8.StoredDailyRecovery.self, PulseSchemaV8.StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self,
        StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV10.StoredExerciseSettings.self,
        PulseSchemaV11.StoredRunTrack.self,
        StoredSessionPhoto.self
    ]

    /// The 8 local models, frozen in V9: `StoredRecoveryReading` (civil day key) and `StoredRunDraft` (points in chunks)
    /// by their frozen copy; `StoredRunDraftChunk`, added in V9, is not part of it.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        PulseSchemaV8.StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        PulseSchemaV8.StoredRunDraft.self, StoredRunHealthSummary.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV8 {
    /// Frozen copy of `StoredDailyRecovery` in V8 (unchanged since V2): do not modify.
    @Model
    public final class StoredDailyRecovery {
        public var id: UUID = UUID()
        public var day: Date = Date()
        public var score: Double = 0
        public var category: String = RecoveryCategory.normal.rawValue
        public var isEstimated: Bool = false
        public var hrvScore: Double?
        public var restingHeartRateScore: Double?
        public var sleepScore: Double?
        public var sdnnMs: Double?
        public var sdnnBaselineMs: Double?
        public var restingHeartRate: Double?
        public var restingHeartRateBaseline: Double?
        public var asleepMinutes: Int?
        public var deepMinutes: Int?
        public var missingFactors: Data?
        public var calibration: Data?
        public var adjustments: Data?
        public var frozenAt: Date?
        public var originalSessionChosen: Bool?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredCheckIn` in V8 (unchanged since V1): do not modify.
    @Model
    public final class StoredCheckIn {
        public var id: UUID = UUID()
        public var day: Date = Date()
        public var sleepAnswer: Int = 0
        public var painAnswer: Int = 0
        public var motivationAnswer: Int = 0
        public var score: Double = 0
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredRecoveryReading` in V8 (unchanged since V7): do not modify.
    @Model
    public final class StoredRecoveryReading {
        @Attribute(.unique) public var day: Date = Date()
        public var sdnnMs: Double?
        public var sdnnBaselineMs: Double?
        public var restingHeartRate: Double?
        public var restingHeartRateBaseline: Double?
        public var asleepMinutes: Int?
        public var deepMinutes: Int?
        public var coreMinutes: Int?
        public var remMinutes: Int?
        public var unspecifiedMinutes: Int?
        public var awakeMinutes: Int?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()

        public init() {}
    }

    /// Frozen copy of `StoredRunDraft` in V8 (unchanged since V5): do not modify.
    @Model
    public final class StoredRunDraft {
        @Attribute(.unique) public var id: UUID = UUID()
        public var payload: Data?
        public var updatedAt: Date = Date()

        public init() {}
    }
}
