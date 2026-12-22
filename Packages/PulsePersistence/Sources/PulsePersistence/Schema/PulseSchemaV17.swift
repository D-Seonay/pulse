import Foundation
import PulseDomain
import SwiftData

/// Dix-septième version (douleurs en cours d'année, #245) : le modèle synchronisé `StoredPainEpisode` (zone, intensité, début,
/// dernière question, guérison) ; aucun modèle existant ne change (migration légère). Champs optionnels ou pourvus d'une valeur
/// par défaut, sans contrainte d'unicité (CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version
/// précédente et ajouter une version : le test d'empreinte échoue sinon.
public enum PulseSchemaV17: VersionedSchema {
    public static let versionIdentifier = Schema.Version(17, 0, 0)

    /// Les 19 modèles synchronisés, figés en V18 : `StoredProgram`, qui gagne le bloc en V18, par sa copie figée ;
    /// `StoredRoutineDay` et `StoredRoutineExercise`, liés au programme par leurs relations, avec lui.
    /// `StoredExerciseSettings`, qui gagne le favori en V19, par sa copie figée en V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV20.StoredProfile.self, PulseSchemaV17.StoredProgram.self, PulseSchemaV17.StoredRoutineDay.self,
        PulseSchemaV17.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self, StoredSupplement.self, StoredSupplementIntake.self,
        StoredBodyMeasurement.self, StoredPersonalRecord.self, PulseSchemaV18.StoredExerciseSettings.self, StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self, StoredPainEpisode.self
    ]

    /// Les 9 modèles locaux, figés en V18.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV17 {
    /// Copie figée de `StoredProgram` en V17 (inchangée depuis la V3) : ne pas modifier.
    @Model
    public final class StoredProgram {
        public var id: UUID = UUID()
        public var name: String = ""
        public var templateID: String?
        public var sessionsPerWeek: Int = 0
        public var weekLayout: Data?
        public var isArchived: Bool = false
        @Relationship(deleteRule: .cascade, inverse: \StoredRoutineDay.program) public var days: [StoredRoutineDay]? = []
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Copie figée de `StoredRoutineDay` en V17 (inchangée depuis la V12) : ne pas modifier.
    @Model
    public final class StoredRoutineDay {
        public var id: UUID = UUID()
        public var order: Int = 0
        public var name: String = ""
        public var kind: String = RoutineDayKind.strength.rawValue
        public var runType: String?
        public var runTargetMinutes: Int?
        public var runTargetKm: Double?
        public var runIntervals: Data?
        public var program: StoredProgram?
        @Relationship(deleteRule: .cascade, inverse: \StoredRoutineExercise.day) public var exercises: [StoredRoutineExercise]? = []
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Copie figée de `StoredRoutineExercise` en V17 (inchangée depuis la V3) : ne pas modifier.
    @Model
    public final class StoredRoutineExercise {
        public var id: UUID = UUID()
        public var order: Int = 0
        public var contentExerciseID: String?
        public var userExerciseID: UUID?
        public var sets: Int = 3
        public var repsMin: Int = 8
        public var repsMax: Int = 12
        public var targetRPE: Double = 8
        public var restSeconds: Int = 90
        public var supersetGroup: Int?
        public var setTargets: Data?
        public var day: StoredRoutineDay?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
