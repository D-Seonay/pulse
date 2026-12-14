import Foundation
import PulseDomain

/// Les règles des illustrations (#183) : chaque référence d'un exercice existe, chaque illustration sert, a un identifiant
/// unique, une description en français et en anglais, et des poses plausibles (`PosePlausibility`).
enum IllustrationRules {
    static func issues(in library: ContentLibrary) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        for exercise in library.exercises {
            if let id = exercise.illustration, library.illustration(id: id) == nil {
                issues.append(ContentIssue(rule: .illustration, subject: exercise.id, message: "illustration inconnue : \(id)"))
            }
        }
        let used = Set(library.exercises.compactMap(\.illustration))
        var seen = Set<String>()
        for illustration in library.illustrations {
            let id = illustration.id
            if !seen.insert(id).inserted {
                issues.append(ContentIssue(rule: .illustration, subject: id, message: "identifiant d'illustration en double"))
            }
            if !ContentValidator.isValidID(id) {
                issues.append(ContentIssue(rule: .illustration, subject: id, message: "identifiant d'illustration invalide"))
            }
            if !used.contains(id) {
                issues.append(ContentIssue(rule: .illustration, subject: id, message: "illustration utilisée par aucun exercice"))
            }
            let description = illustration.description
            if description.fr.isEmpty || (description.en ?? "").isEmpty {
                issues.append(ContentIssue(rule: .illustration, subject: id, message: "description française ou anglaise manquante"))
            }
            issues += PosePlausibility.issues(in: illustration).map {
                ContentIssue(rule: .illustration, subject: id, message: $0)
            }
        }
        return issues
    }
}
