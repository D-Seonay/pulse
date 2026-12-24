import Foundation
import PulseDomain
import SwiftData

/// Fifteenth version (week dated by civil day, #210): `StoredScheduledDay`, synced, gains `dayKey` and `movedFromDayKey`
/// (« 2026-11-27 »), optional: a session that is placed, moved or validated stays on its day after a time zone change,
/// like scores and check-ins since V9. No uniqueness constraint (lightweight migration, CloudKit). The keys of existing
/// rows are filled in, and duplicates for the same day and the same program are removed, by `DayKeyRepair` when the store
/// opens. Before changing a shared model, freeze its copy in the previous version and add a version: the fingerprint test
/// fails otherwise.
public enum PulseSchemaV15: VersionedSchema {
    public static let versionIdentifier = Schema.Version(15, 0, 0)

    /// The 18 synced models, frozen in V16: `StoredProfile`, which gains the weight goal in V16, by its frozen copy.
    /// `StoredProgram`, which gains the block in V18, and its days and exercises by their frozen copy in V17.
    /// `StoredExerciseSettings`, which gains the favorite in V19, by its frozen copy in V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV15.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self, StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// The 9 local models, frozen in V16.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV15 {
    /// Frozen copy of `StoredProfile` in V15 (unchanged since V13): do not modify.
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
        public var womenBarWeightKg: Double = 15
        public var ezBarWeightKg: Double = 10
        public var trapBarWeightKg: Double = 25
        public var trainingAge: String?
        public var trainingAgeSetAt: Date?
        public var defaultRestSeconds: Int = 90
        public var autoWarmupEnabled: Bool = true
        public var theme: String = Theme.amber.rawValue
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
