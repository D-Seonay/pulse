import Foundation
import PulseDomain
import SwiftData

/// Treizième version (apparence) : `StoredProfile` gagne l'apparence choisie (`appearance` : `system`, `light` ou `dark`), avec
/// une valeur par défaut, `light`, qui garde les profils existants sur papier. Sans contrainte d'unicité (migration légère,
/// CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une version : le test
/// d'empreinte échoue sinon.
public enum PulseSchemaV13: VersionedSchema {
    public static let versionIdentifier = Schema.Version(13, 0, 0)

    /// Les 18 modèles synchronisés, figés en V14 : `StoredSupplement`, qui gagne le ratio par kilo en V14, par sa copie figée.
    /// `StoredProgram`, qui gagne le bloc en V18, et ses jours et exercices par leur copie figée en V17.
    /// `StoredExerciseSettings`, qui gagne le favori en V19, par sa copie figée en V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV15.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// Les 9 modèles locaux, figés en V14.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV13 {
    /// Copie figée de `StoredSupplement` en V13 (inchangée depuis la V1) : ne pas modifier.
    @Model
    public final class StoredSupplement {
        public var id: UUID = UUID()
        public var name: String = ""
        public var form: String = SupplementForm.powder.rawValue
        public var dose: Double = 0
        public var unit: String = DoseUnit.gram.rawValue
        public var timing: String = SupplementTiming.fixedTime.rawValue
        public var timeOfDayMinutes: Int?
        public var days: String = SupplementDays.everyDay.rawValue
        public var customWeekdays: Data?
        public var stockDoses: Double?
        public var lowStockThreshold: Double?
        public var reminderEnabled: Bool = false
        public var healthKitType: String?
        public var isArchived: Bool = false
        public var order: Int = 0
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
