import Foundation
import SwiftData

/// Dix-huitième version (blocs de programme, #247) : `StoredProgram` gagne le bloc qui l'organise, sa durée en semaines
/// (`blockWeeks`) et son premier lundi en jour civil (`blockStartDayKey`, « 2026-12-14 »), optionnels : un programme existant
/// se relit sans bloc. Sans contrainte d'unicité (migration légère, CloudKit). Avant de modifier un modèle partagé, figer sa
/// copie dans la version précédente et ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV18: VersionedSchema {
    public static let versionIdentifier = Schema.Version(18, 0, 0)

    /// Les 19 modèles synchronisés, figés en V19 : `StoredExerciseSettings`, qui gagne le favori en V19, par sa copie figée.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV20.StoredProfile.self, StoredProgram.self, StoredRoutineDay.self, StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self,
        StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self,
        PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self, StoredSessionPhoto.self, StoredJournalEntry.self,
        StoredPainEpisode.self
    ]

    /// Les 9 modèles locaux, figés en V19.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV18 {
    /// Copie figée de `StoredExerciseSettings` en V18 (inchangée depuis la V11) : ne pas modifier.
    @Model
    public final class StoredExerciseSettings {
        public var id: UUID = UUID()
        public var contentExerciseID: String?
        public var userExerciseID: UUID?
        public var incrementKg: Double?
        public var warmupSetCount: Int?
        public var barType: String?
        public var rpeEnabled: Bool = true
        public var progressionEnabled: Bool = true
        public var goalWeightKg: Double?
        public var goalReps: Int?
        public var goalSetAt: Date?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
