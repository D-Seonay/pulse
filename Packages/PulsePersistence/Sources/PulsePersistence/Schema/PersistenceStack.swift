import Foundation
import os
import PulseDomain
import SwiftData

/// Where the data lives: iCloud, local file only, or memory (tests).
public enum StoreMode: Sendable, Equatable {
    case cloud
    case localOnly
    case inMemory
}

/// Builds the SwiftData container with two configurations: `synced` (private CloudKit) and `local` (never synced).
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
         StoredRunDraft.self, StoredRunHealthSummary.self, StoredRunDraftChunk.self, StoredMixedDraft.self]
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
            OtherV22Repair.migrateIfNeeded(in: directory)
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

    /// Stores `synced.store` and `local.store` in `directory`, without CloudKit, migrated to the latest version.
    public static func makeContainer(directory: URL, repair: DayKeyRepairTiming = .beforeReturning) throws -> ModelContainer {
        OtherV22Repair.migrateIfNeeded(in: directory)
        return try makeContainer(configurations: [
            ModelConfiguration("synced", schema: Schema(syncedModels), url: directory.appending(path: "synced.store"),
                               cloudKitDatabase: .none),
            ModelConfiguration("local", schema: Schema(localModels), url: directory.appending(path: "local.store"),
                               cloudKitDatabase: .none)
        ], repair: repair)
    }

    /// Migrates to the latest version, then gives a civil day key to the rows that have none and removes the duplicates of the
    /// same day (V9; dated week in V15). A repair that fails does not prevent opening: reads already deduplicate, and it will
    /// run again at the next launch. The same holds while a background repair has not run yet.
    private static func makeContainer(configurations: [ModelConfiguration],
                                      repair: DayKeyRepairTiming = .beforeReturning) throws -> ModelContainer {
        let container = try ModelContainer(for: Schema(versionedSchema: PulseSchemaV23.self), migrationPlan: PulseMigrationPlan.self,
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
            logger.failure("Cannot repair the calendar days", error)
        }
    }

    /// The folder of the app's `synced.store` and `local.store`, iCloud or local only.
    static var storeFolder: URL {
        URL.applicationSupportDirectory.appending(path: "Pulse", directoryHint: .isDirectory)
    }

    private static func storeDirectory() throws -> URL {
        let directory = storeFolder
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
