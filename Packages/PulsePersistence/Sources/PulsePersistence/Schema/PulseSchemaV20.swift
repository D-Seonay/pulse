import Foundation
import PulseDomain
import SwiftData

/// Twentieth version (cardio distance): `StoredWorkoutSet` gains `distanceMeters`, an optional real number: existing sets
/// read back without a distance. No uniqueness constraint (lightweight migration, CloudKit). Before changing a shared
/// model, freeze its copy in the previous version and add a version: the fingerprint test fails otherwise.
public enum PulseSchemaV20: VersionedSchema {
    public static let versionIdentifier = Schema.Version(20, 0, 0)

    /// The 19 synced models, frozen in V21: `StoredProfile`, which gains the training breaks in V21, by its frozen copy.
    /// `StoredProgram`, `StoredRoutineDay` and `StoredRoutineExercise`, which change in V22, by their frozen copies in V21;
    /// the session and its sets, unchanged since V20 and until V23, by their frozen copies in V22.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV20.StoredProfile.self, PulseSchemaV21.StoredProgram.self, PulseSchemaV21.StoredRoutineDay.self,
        PulseSchemaV21.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV22.StoredWorkoutSession.self, PulseSchemaV22.StoredWorkoutSet.self, StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self, StoredPainEpisode.self
    ]

    /// The 9 local models, frozen in V21.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV20 {
    /// Frozen copy of `StoredProfile` in V20 (unchanged since V16): do not modify.
    @Model
    public final class StoredProfile {
        public var id: UUID = UUID()
        public var firstName: String?
        public var sex: String = Sex.unspecified.rawValue
        public var birthDate: Date?
        public var heightCm: Double?
        public var weightKg: Double?
        /// Added in V16.
        public var targetWeightKg: Double?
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
        public var womenBarWeightKg: Double = 15
        public var ezBarWeightKg: Double = 10
        public var trapBarWeightKg: Double = 25
        public var trainingAge: String?
        public var trainingAgeSetAt: Date?
        public var defaultRestSeconds: Int = 90
        public var autoWarmupEnabled: Bool = true
        public var theme: String = Theme.amber.rawValue
        /// Added in V13.
        public var appearance: String = Appearance.light.rawValue
        public var morningScoreNotification: Bool = true
        public var morningScoreDeadlineMinutes: Int?
        public var supplementRemindersEnabled: Bool = true
        public var restTimerNotificationEnabled: Bool = true
        public var sleepGoalMinutes: Int?
        public var weekdayWakeMinutes: Int?
        public var weekendWakeMinutes: Int?
        public var bedtimeReminderEnabled: Bool = false
        public var bedtimeReminderLeadMinutes: Int?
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
