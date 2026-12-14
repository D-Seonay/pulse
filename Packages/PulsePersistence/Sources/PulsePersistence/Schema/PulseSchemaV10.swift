import Foundation
import PulseDomain
import SwiftData

/// Dixième version (journal) : le modèle synchronisé `StoredJournalEntry`, une entrée par jour civil (tags du soir et note) ;
/// aucun modèle existant ne change (migration légère). Pas de contrainte d'unicité : CloudKit les refuse.
/// Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une version :
/// le test d'empreinte échoue sinon.
public enum PulseSchemaV10: VersionedSchema {
    public static let versionIdentifier = Schema.Version(10, 0, 0)

    /// Les 18 modèles synchronisés, figés en V11 : `StoredProfile` (barres et ancienneté) et `StoredExerciseSettings` (barre,
    /// RPE, progression et objectif à long terme), qui changent en V11, par leur copie figée ; le programme, ses jours, leurs
    /// exercices et le tracé de course, qui changent en V12, par leur copie figée en V11.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV10.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        StoredDailyRecovery.self,
        StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self,
        StoredPersonalRecord.self,
        PulseSchemaV10.StoredExerciseSettings.self, PulseSchemaV11.StoredRunTrack.self, StoredSessionPhoto.self,
        StoredJournalEntry.self
    ]

    /// Les 9 modèles locaux, figés en V11.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV10 {
    /// Copie figée de `StoredProfile` en V10 (inchangée depuis la V8) : ne pas modifier.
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

    /// Copie figée de `StoredExerciseSettings` en V10 (inchangée depuis la V3) : ne pas modifier.
    @Model
    public final class StoredExerciseSettings {
        public var id: UUID = UUID()
        public var contentExerciseID: String?
        public var userExerciseID: UUID?
        public var incrementKg: Double?
        public var warmupSetCount: Int?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
