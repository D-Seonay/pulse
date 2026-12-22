import Foundation
import os
import PulseDomain
import SwiftData

/// Où vivent les données : iCloud, fichier local seul, ou mémoire (tests).
public enum StoreMode: Sendable, Equatable {
    case cloud
    case localOnly
    case inMemory
}

/// Construit le conteneur SwiftData à deux configurations : `synced` (CloudKit privé) et `local` (jamais synchronisé).
public enum PersistenceStack {
    public static let cloudContainerIdentifier = "iCloud.fr.seonay.pulse"

    public static var syncedModels: [any PersistentModel.Type] {
        [StoredProfile.self, StoredProgram.self, StoredRoutineDay.self, StoredRoutineExercise.self, StoredUserExercise.self,
         StoredWorkoutSession.self, StoredWorkoutSet.self, StoredScheduledDay.self, StoredDailyRecovery.self, StoredCheckIn.self,
         StoredSupplement.self, StoredSupplementIntake.self, StoredBodyMeasurement.self, StoredPersonalRecord.self,
         StoredExerciseSettings.self, StoredRunTrack.self, StoredSessionPhoto.self, StoredJournalEntry.self,
         StoredPainEpisode.self]
    }

    public static var localModels: [any PersistentModel.Type] {
        [StoredCachedHealthSample.self, StoredHealthQueryAnchor.self, StoredActiveSessionSnapshot.self,
         StoredRecoveryReading.self, StoredImportedWorkout.self, StoredImportedBodyMeasurement.self,
         StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self]
    }

    public static func makeContainer(mode: StoreMode) throws -> ModelContainer {
        switch mode {
        case .inMemory:
            return try makeContainer(configurations: [
                ModelConfiguration("synced", schema: Schema(syncedModels), isStoredInMemoryOnly: true, cloudKitDatabase: .none),
                ModelConfiguration("local", schema: Schema(localModels), isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            ])
        case .localOnly:
            return try makeContainer(directory: try storeDirectory(), repair: .background)
        case .cloud:
            let directory = try storeDirectory()
            return try makeContainer(configurations: [
                ModelConfiguration("synced", schema: Schema(syncedModels), url: directory.appending(path: "synced.store"),
                                   cloudKitDatabase: .private(cloudContainerIdentifier)),
                ModelConfiguration("local", schema: Schema(localModels), url: directory.appending(path: "local.store"),
                                   cloudKitDatabase: .none)
            ], repair: .background)
        }
    }

    /// When the day key repair runs after the store opens.
    public enum DayKeyRepairTiming: Sendable {
        /// Before the container is returned (tests read the repaired rows right away).
        case beforeReturning
        /// On a utility task, off the caller's thread: the app opens its store on the main thread at every launch, background
        /// launches included, and the repair fetches every score, check-in, scheduled day and reading (#291).
        case background
    }

    /// Magasins `synced.store` et `local.store` dans `directory`, sans CloudKit, migrés jusqu'à la dernière version.
    public static func makeContainer(directory: URL, repair: DayKeyRepairTiming = .beforeReturning) throws -> ModelContainer {
        try makeContainer(configurations: [
            ModelConfiguration("synced", schema: Schema(syncedModels), url: directory.appending(path: "synced.store"),
                               cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ], repair: repair)
    }

    /// Migre jusqu'à la dernière version, puis donne leur clé de jour civil aux lignes qui n'en ont pas et retire les doublons d'un
    /// même jour (V9 ; semaine datée en V15). Une réparation qui échoue n'empêche pas l'ouverture : les lectures dédoublonnent
    /// déjà, et elle repassera au lancement suivant. The same holds while a background repair has not run yet.
    private static func makeContainer(configurations: [ModelConfiguration],
                                      repair: DayKeyRepairTiming = .beforeReturning) throws -> ModelContainer {
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV21.self), migrationPlan: PulseMigrationPlan.self,
                                           configurations: configurations)
        switch repair {
        case .beforeReturning:
            repairDays(in: container)
        case .background:
            Task.detached(priority: .utility) { repairDays(in: container) }
        }
        return container
    }

    private static func repairDays(in container: ModelContainer) {
        do {
            try DayKeyRepair.run(in: ModelContext(container), calendar: .autoupdatingCurrent, now: Date())
        } catch {
            logger.failure("Réparation des jours civils impossible", error)
        }
    }

    private static func storeDirectory() throws -> URL {
        let directory = URL.applicationSupportDirectory.appending(path: "Pulse", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
