import AppIntents
import Foundation
import PulseContent
import PulseDomain
import PulsePersistence
import PulseServices
import SwiftData

extension AppDependencies {
    /// The preferred store does not open: the error is logged (nothing else would show it, the app restarts in memory), then
    /// kept with its message and whether a newer build wrote the store.
    static func storeFailure(logging error: any Error) -> StoreFailure {
        logger.failure("SwiftData store not opened, falling back to memory", error)
        let fromNewerBuild = StoreVersionProbe.appStoreHasUnknownVersion()
        if fromNewerBuild { logger.error("The store has a schema version this build does not know") }
        return StoreFailure(message: String(localized: "Le stockage n'a pas pu être ouvert ; les données ne seront pas conservées."),
                            isFromNewerBuild: fromNewerBuild)
    }

    static func crash(_ error: (any Error)?) -> Never {
        fatalError("Cannot create the SwiftData container: \(error.map { String(describing: $0) } ?? "unknown")")
    }

    /// The full recompute of records, once per app version and after an iCloud import (#214); the repaired version lives in the
    /// preferences suite that the full deletion empties.
    static func recordsRepair(_ wiring: Wiring, _ records: RecordsService) -> RecordsRepair {
        RecordsRepair(store: UserDefaultsRecordsRepairStore(suiteName: wiring.defaultsSuite), appVersion: appVersion) {
            _ = try await records.recomputeAll()
        }
    }

    /// Reads the iCloud imports, whose history token lives in the same preferences suite (#275).
    static func cloudImports(_ wiring: Wiring, _ container: ModelContainer) -> CloudImportHistory {
        CloudImportHistory(modelContainer: container, state: UserDefaultsImportHistoryStateStore(suiteName: wiring.defaultsSuite))
    }

    /// The records recompute, with the expected missing sets kept in the same suite (#275).
    static func makeRecords(_ wiring: Wiring, workouts: any WorkoutRepository, records: any PersonalRecordRepository,
                            userExercises: any UserExerciseRepository, content: ContentLibrary) -> RecordsService {
        RecordsService(workouts: workouts, records: records, userExercises: userExercises, library: content, now: wiring.now,
                       missingSets: UserDefaultsMissingSetLog(suiteName: wiring.defaultsSuite))
    }

    /// True when the preferred store did not open: the repositories are those of an empty in-memory fallback store that only a relaunch
    /// replaces. Nothing must write to it in the background and let the user think it is saved (#216).
    var isStorageUnavailable: Bool { storeError != nil }

    /// True when the store did not open because a newer build wrote it: only reinstalling that build reads it again.
    var storeIsFromNewerBuild: Bool { storeError?.isFromNewerBuild ?? false }

    /// What a Siri shortcut answers then, instead of reading or writing in the fallback store; `nil` when the store is open.
    var storageRefusal: String? {
        isStorageUnavailable ? StorageUnavailableText.shortcutReply : nil
    }

    /// Throws the error Siri speaks when the store is not open: a shortcut's supplement and exercise lookups do not answer
    /// « introuvable » on the fallback store.
    func requireStorage() throws {
        if isStorageUnavailable { throw StorageUnavailableError() }
    }
}

/// Why the preferred store did not open, for the debug screen and the storage unavailable screen.
struct StoreFailure: Sendable, Equatable {
    /// The message of the debug screen.
    let message: String
    /// The store was written by a schema version this build does not list (a newer build, or another schema under the same
    /// number): SwiftData refuses it, and freeing space or restarting the iPhone would not help.
    let isFromNewerBuild: Bool
}

/// The error of a shortcut when the store did not open, spoken by Siri and the Shortcuts app in the app's language.
struct StorageUnavailableError: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(StorageUnavailableText.shortcutReply)" }
}
