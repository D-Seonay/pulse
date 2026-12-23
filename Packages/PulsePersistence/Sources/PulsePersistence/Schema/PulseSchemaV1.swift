import Foundation
import PulseDomain
import SwiftData

/// First schema version, frozen. Any later change goes through a new version and a migration stage.
/// Before changing a shared model, freeze its copy in the previous version and add a version:
/// the fingerprint test fails otherwise.
public enum PulseSchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)

    /// Local list frozen in M8a: the three local models added in V4 are not part of it.
    private static var frozenLocalModels: [any PersistentModel.Type] {
        [StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self]
    }

    /// The current models, except those that changed since V1, replaced by their frozen copy: the six training models changed
    /// in V3 had not changed between V1 and V2, hence their frozen V2 copies.
    public static var models: [any PersistentModel.Type] {
        [StoredProfile.self, PulseSchemaV2.StoredProgram.self, PulseSchemaV2.StoredRoutineDay.self,
         PulseSchemaV2.StoredRoutineExercise.self, PulseSchemaV2.StoredUserExercise.self,
         PulseSchemaV2.StoredWorkoutSession.self, PulseSchemaV2.StoredWorkoutSet.self, PulseSchemaV14.StoredScheduledDay.self,
         StoredDailyRecovery.self, PulseSchemaV8.StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self,
         PulsePersistence.StoredSupplementIntake.self, PulsePersistence.StoredBodyMeasurement.self,
         PulsePersistence.StoredPersonalRecord.self] + frozenLocalModels
    }
}

extension PulseSchemaV1 {
    /// Frozen copy of `StoredProfile` in V1 (863127d): do not modify.
    @Model
    public final class StoredProfile {
        public var id: UUID = UUID()
        public var sex: String = Sex.unspecified.rawValue
        public var birthDate: Date?
        public var heightCm: Double?
        public var weightKg: Double?
        public var strengthLevel: String = TrainingLevel.beginner.rawValue
        public var runningLevel: String = TrainingLevel.beginner.rawValue
        public var focus: Double = 0.5
        public var trainingDaysPerWeek: Int = 3
        public var restWeekdays: Data?
        public var equipmentAccess: String = EquipmentAccess.fullGym.rawValue
        public var painAreas: Data?
        public var weightUnit: String = WeightUnit.kg.rawValue
        public var adaptationEnabled: Bool = true
        public var antiInterferenceRulesDisabled: Data?
        public var upperIncrementKg: Double = 2.5
        public var lowerIncrementKg: Double = 5
        public var barWeightKg: Double = 20
        public var availablePlatesKg: Data?
        public var defaultRestSeconds: Int = 90
        public var autoWarmupEnabled: Bool = true
        public var theme: String = Theme.amber.rawValue
        public var morningScoreNotification: Bool = true
        public var morningScoreDeadlineMinutes: Int?
        public var supplementRemindersEnabled: Bool = true
        public var restTimerNotificationEnabled: Bool = true
        public var onboardingCompletedAt: Date?
        public var activeProgramID: UUID?
        public var deloadWeekStartedAt: Date?
        public var deloadDeclinedAt: Date?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Frozen copy of `StoredDailyRecovery` in V1 (863127d): do not modify.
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
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
