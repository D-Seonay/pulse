import AppIntents
import Foundation
import PulseContent
import PulseDomain
import PulsePersistence
import PulseServices
import SwiftData

extension AppDependencies {
    /// Le magasin préféré ne s'ouvre pas : l'erreur est journalisée (sinon rien ne la montrerait, l'app repart en mémoire),
    /// puis le message affiché à l'utilisateur.
    static func storeFailureMessage(logging error: any Error) -> String {
        logger.failure("Magasin SwiftData non ouvert, repli en mémoire", error)
        return String(localized: "Le stockage n'a pas pu être ouvert ; les données ne seront pas conservées.")
    }

    static func crash(_ error: (any Error)?) -> Never {
        fatalError("Impossible de créer le conteneur SwiftData : \(error.map { String(describing: $0) } ?? "inconnu")")
    }

    /// Le recalcul complet des records, une fois par version de l'app et après un import iCloud (#214) ; la version réparée
    /// vit dans la suite de préférences que la suppression totale vide.
    static func recordsRepair(_ wiring: Wiring, _ records: RecordsService) -> RecordsRepair {
        RecordsRepair(store: UserDefaultsRecordsRepairStore(suiteName: wiring.defaultsSuite), appVersion: appVersion) {
            _ = try await records.recomputeAll()
        }
    }

    /// La lecture des imports iCloud, dont le jeton d'historique vit dans la même suite de préférences (#275).
    static func cloudImports(_ wiring: Wiring, _ container: ModelContainer) -> CloudImportHistory {
        CloudImportHistory(modelContainer: container, state: UserDefaultsImportHistoryStateStore(suiteName: wiring.defaultsSuite))
    }

    /// Le recalcul des records, avec les séries manquantes attendues retenues dans la même suite (#275).
    static func makeRecords(_ wiring: Wiring, workouts: any WorkoutRepository, records: any PersonalRecordRepository,
                            userExercises: any UserExerciseRepository, content: ContentLibrary) -> RecordsService {
        RecordsService(workouts: workouts, records: records, userExercises: userExercises, library: content, now: wiring.now,
                       missingSets: UserDefaultsMissingSetLog(suiteName: wiring.defaultsSuite))
    }

    /// Vrai quand le magasin préféré ne s'est pas ouvert : les dépôts sont ceux d'un magasin de secours en mémoire, vide, que
    /// seule une relance remplace. Rien ne doit s'y écrire en arrière-plan en laissant croire que c'est enregistré (#216).
    var isStorageUnavailable: Bool { storeError != nil }

    /// Ce qu'un raccourci Siri répond alors au lieu de lire ou d'écrire dans le magasin de secours ; `nil` magasin ouvert.
    var storageRefusal: String? {
        isStorageUnavailable ? StorageUnavailableText.shortcutReply : nil
    }

    /// Lève l'erreur que Siri dit, magasin non ouvert : les recherches de compléments et d'exercices d'un raccourci ne
    /// répondent pas « introuvable » sur le magasin de secours.
    func requireStorage() throws {
        if isStorageUnavailable { throw StorageUnavailableError() }
    }
}

/// L'erreur d'un raccourci quand le magasin ne s'est pas ouvert, dite par Siri et l'app Raccourcis dans la langue de l'app.
struct StorageUnavailableError: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(StorageUnavailableText.shortcutReply)" }
}
