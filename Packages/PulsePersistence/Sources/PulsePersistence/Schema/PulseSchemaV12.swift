import Foundation
import PulseDomain
import SwiftData

/// Douzième version (fractionné guidé) : `StoredRoutineDay` gagne la structure du fractionné (`runIntervals`, JSON) et
/// `StoredRunTrack` les efforts courus (`intervalEfforts`, JSON), pour leur allure. Tous deux optionnels, sans contrainte
/// d'unicité (migration légère, CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version précédente et
/// ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV12: VersionedSchema {
    public static let versionIdentifier = Schema.Version(12, 0, 0)

    /// Les 18 modèles synchronisés, figés en V13 : `StoredProfile`, qui gagne l'apparence en V13, par sa copie figée ;
    /// `StoredSupplement`, qui gagne le ratio par kilo en V14, par sa copie figée en V13.
    /// `StoredProgram`, qui gagne le bloc en V18, et ses jours et exercices par leur copie figée en V17.
    /// `StoredExerciseSettings`, qui gagne le favori en V19, par sa copie figée en V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV12.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// Les 9 modèles locaux, figés en V13.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV12 {
    /// Copie figée de `StoredProfile` en V12 (inchangée depuis la V11) : ne pas modifier.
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
