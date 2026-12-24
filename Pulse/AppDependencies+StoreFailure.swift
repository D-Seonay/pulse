import AppIntents
import Foundation
import PulseContent
import PulseDomain
import PulsePersistence
import PulseServices
import SwiftData

extension AppDependencies {
    /// The preferred store does not open: the error is logged (nothing else would show it, the app restarts in memory), then the
    /// message shown to the user.
    static func storeFailureMessage(logging error: any Error) -> String {
        logger.failure("Magasin SwiftData non ouvert, repli en mémoire", error)
        return String(localized: "Le stockage n'a pas pu être ouvert ; les données ne seront pas conservées.")
    }

    static func crash(_ error: (any Error)?) -> Never {
        fatalError("Impossible de créer le conteneur SwiftData : \(error.map { String(describing: $0) } ?? "inconnu")")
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

/// The error of a shortcut when the store did not open, spoken by Siri and the Shortcuts app in the app's language.
struct StorageUnavailableError: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(StorageUnavailableText.shortcutReply)" }
}
