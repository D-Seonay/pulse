import Foundation
import PulseDomain
import SwiftData

/// Quatorzième version (dose selon le poids, #182) : `StoredSupplement` gagne le ratio par kilo saisi par l'utilisateur
/// (`dosePerKg`), optionnel : un complément existant se relit en dose fixe. Sans contrainte d'unicité (migration légère,
/// CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une version : le test
/// d'empreinte échoue sinon.
public enum PulseSchemaV14: VersionedSchema {
    public static let versionIdentifier = Schema.Version(14, 0, 0)

    /// Les 18 modèles synchronisés, figés en V15 : `StoredScheduledDay`, qui gagne ses clés de jour civil en V15, par sa copie
    /// figée.
    /// `StoredProgram`, qui gagne le bloc en V18, et ses jours et exercices par leur copie figée en V17.
    /// `StoredExerciseSettings`, qui gagne le favori en V19, par sa copie figée en V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV15.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self,
        StoredUserExercise.self, PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self,
        StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// Les 9 modèles locaux, figés en V15.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV14 {
    /// Copie figée de `StoredScheduledDay` en V14 (inchangée depuis la V1) : ne pas modifier.
    @Model
    public final class StoredScheduledDay {
        public var id: UUID = UUID()
        public var date: Date = Date()
        public var programID: UUID?
        public var routineDayID: UUID?
        public var title: String = ""
        public var kind: String = ScheduledDayKind.strength.rawValue
        public var status: String = ScheduledDayStatus.planned.rawValue
        public var movedFromDate: Date?
        public var moveReason: String?
        public var moveReasonText: String?
        public var validatedManually: Bool = false
        public var sessionID: UUID?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
