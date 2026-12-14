import Foundation
import PulseDomain
import SwiftData

/// Quinzième version (semaine datée par jour civil, #210) : `StoredScheduledDay`, synchronisé, gagne `dayKey` et
/// `movedFromDayKey` (« 2026-11-27 »), optionnelles : la séance placée, déplacée ou validée reste sur son jour après un
/// changement de fuseau, comme les scores et les check-ins depuis la V9. Sans contrainte d'unicité (migration légère, CloudKit).
/// Les clés des lignes existantes sont remplies, et les doublons d'un même jour et d'un même programme retirés, par
/// `DayKeyRepair` à l'ouverture du magasin. Avant de modifier un modèle partagé, figer sa copie dans la version précédente et
/// ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV15: VersionedSchema {
    public static let versionIdentifier = Schema.Version(15, 0, 0)

    /// Les 18 modèles synchronisés, figés en V16 : `StoredProfile`, qui gagne l'objectif de poids en V16, par sa copie figée.
    /// `StoredProgram`, qui gagne le bloc en V18, et ses jours et exercices par leur copie figée en V17.
    /// `StoredExerciseSettings`, qui gagne le favori en V19, par sa copie figée en V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV15.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self, StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// Les 9 modèles locaux, figés en V16.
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
    /// Copie figée de `StoredProfile` en V15 (inchangée depuis la V13) : ne pas modifier.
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
