import Foundation
import PulseDomain
import SwiftData

/// Onzième version (réglages par exercice, tendance) : `StoredProfile` gagne les poids des barres femme, EZ et trap bar et
/// l'ancienneté en musculation avec sa date de saisie ; `StoredExerciseSettings` gagne la barre retenue, le RPE et la
/// progression actifs et l'objectif à long terme. Tous optionnels ou avec valeur par défaut, sans contrainte d'unicité
/// (migration légère, CloudKit). Avant de modifier un modèle partagé, figer sa copie dans la version précédente et ajouter une
/// version : le test d'empreinte échoue sinon.
public enum PulseSchemaV11: VersionedSchema {
    public static let versionIdentifier = Schema.Version(11, 0, 0)

    /// Les 18 modèles synchronisés, figés en V12 : `StoredRoutineDay` (fractionné guidé) et `StoredRunTrack` (efforts du
    /// fractionné), qui changent en V12, par leur copie figée ; `StoredProgram` et `StoredRoutineExercise`, liés au jour par
    /// leurs relations, avec eux. `StoredProfile`, qui change en V13, par sa copie figée en V12.
    /// `StoredExerciseSettings`, qui gagne le favori en V19, par sa copie figée en V18.
    static let syncedModels: [any PersistentModel.Type] = [
        PulseSchemaV12.StoredProfile.self, PulseSchemaV11.StoredProgram.self, PulseSchemaV11.StoredRoutineDay.self,
        PulseSchemaV11.StoredRoutineExercise.self, StoredUserExercise.self,
        PulseSchemaV19.StoredWorkoutSession.self, PulseSchemaV19.StoredWorkoutSet.self,
        PulseSchemaV14.StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self, PulseSchemaV13.StoredSupplement.self,
        StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self,
        PulseSchemaV18.StoredExerciseSettings.self, PulseSchemaV11.StoredRunTrack.self,
        StoredSessionPhoto.self, StoredJournalEntry.self
    ]

    /// Les 9 modèles locaux, figés en V12.
    static let localModels: [any PersistentModel.Type] = [
        StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
        StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
        StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self
    ]

    public static var models: [any PersistentModel.Type] {
        syncedModels + localModels
    }
}

extension PulseSchemaV11 {
    /// Copie figée de `StoredProgram` en V11 (inchangée depuis la V3) : ne pas modifier.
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

    /// Copie figée de `StoredRoutineDay` en V11 (inchangée depuis la V3) : ne pas modifier.
    @Model
    public final class StoredRoutineDay {
        public var id: UUID = UUID()
        public var order: Int = 0
        public var name: String = ""
        public var kind: String = RoutineDayKind.strength.rawValue
        public var runType: String?
        public var runTargetMinutes: Int?
        public var runTargetKm: Double?
        public var program: StoredProgram?
        @Relationship(deleteRule: .cascade, inverse: \StoredRoutineExercise.day) public var exercises: [StoredRoutineExercise]? = []
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }

    /// Copie figée de `StoredRoutineExercise` en V11 (inchangée depuis la V3) : ne pas modifier.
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

    /// Copie figée de `StoredRunTrack` en V11 (inchangée depuis la V5) : ne pas modifier.
    @Model
    public final class StoredRunTrack {
        public var id: UUID = UUID()
        @Attribute(.externalStorage) public var points: Data?
        public var splits: Data?
        public var elevationGainMeters: Double?
        public var createdAt: Date = Date()
        public var updatedAt: Date = Date()
        public var deletedAt: Date?

        public init() {}
    }
}
