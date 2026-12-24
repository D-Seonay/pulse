import Foundation
import PulseDomain
import SwiftData

/// Seventh version (sleep stages): `StoredRecoveryReading`, local, gains the minutes of light sleep, REM, asleep
/// with no stage and awake, optional (lightweight migration). No synced model changes: stages do not go to iCloud.
/// Before changing a shared model, freeze its copy in the previous version and add a version:
/// the fingerprint test fails otherwise.
public enum PulseSchemaV7: VersionedSchema {
    public static let versionIdentifier = Schema.Version(7, 0, 0)

    /// The 17 synced models, frozen in V8: `StoredProfile`, which gains the sleep settings in V8, by its frozen copy;
    /// `StoredDailyRecovery` and `StoredCheckIn`, which gain their day key in V9, by their frozen copy in V8.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV7.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        PulseSchemaV8.StoredDailyRecovery.self, PulseSchemaV8.StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self,
        StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV10.StoredExerciseSettings.self,
        PulseSchemaV11.StoredRunTrack.self,
        StoredSessionPhoto.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + PulseSchemaV8.localModels
    }
}

extension PulseSchemaV7 {
    /// Frozen copy of `StoredProfile` in V7: do not modify.
    @Model
    public final class StoredProfile {
        public var id: UUID = UUID()
        public var firstName: String?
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
}
