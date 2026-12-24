import Foundation
import PulseDomain

/// The illustration rules (#183): every reference of an exercise exists, every illustration is used, has a unique
/// identifier, a description in French and in English, and plausible poses (`PosePlausibility`).
enum IllustrationRules {
    static func issues(in library: ContentLibrary) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        for exercise in library.exercises {
            if let id = exercise.illustration, library.illustration(id: id) == nil {
                issues.append(ContentIssue(rule: .illustration, subject: exercise.id, message: "unknown illustration: \(id)"))
            }
        }
        let used = Set(library.exercises.compactMap(\.illustration))
        var seen = Set<String>()
        for illustration in library.illustrations {
            let id = illustration.id
            if !seen.insert(id).inserted {
                issues.append(ContentIssue(rule: .illustration, subject: id, message: "duplicate illustration identifier"))
            }
            if !ContentValidator.isValidID(id) {
                issues.append(ContentIssue(rule: .illustration, subject: id, message: "invalid illustration identifier"))
            }
            if !used.contains(id) {
                issues.append(ContentIssue(rule: .illustration, subject: id, message: "illustration used by no exercise"))
            }
            let description = illustration.description
            if description.fr.isEmpty || (description.en ?? "").isEmpty {
                issues.append(ContentIssue(rule: .illustration, subject: id, message: "French or English description missing"))
            }
            issues += PosePlausibility.issues(in: illustration).map {
                ContentIssue(rule: .illustration, subject: id, message: $0)
            }
        }
        return issues
    }
}
