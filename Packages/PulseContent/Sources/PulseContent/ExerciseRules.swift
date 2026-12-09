import Foundation
import PulseDomain

/// Règles propres à un exercice, évaluées dans l'ordre de la spec M2 §4.1.
enum ExerciseRules {
    static func issues(for exercise: Exercise, in library: ContentLibrary) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        func add(_ rule: ContentRule, _ message: String) {
            issues.append(ContentIssue(rule: rule, subject: exercise.id, message: message))
        }
        if !ContentValidator.isValidID(exercise.id) {
            add(.idFormat, "identifiant attendu en kebab-case ASCII")
        }
        if exercise.name.fr.trimmingCharacters(in: .whitespaces).isEmpty
            || (exercise.name.en ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
            add(.nameMissing, "nom fr et en obligatoires")
        }
        if !(1...3).contains(exercise.primaryMuscles.count) || Set(exercise.primaryMuscles).count != exercise.primaryMuscles.count {
            add(.primaryMuscles, "1 à 3 muscles principaux sans doublon")
        }
        if exercise.secondaryMuscles.count > 4 || !Set(exercise.secondaryMuscles).isDisjoint(with: exercise.primaryMuscles) {
            add(.secondaryMuscles, "0 à 4 stabilisateurs, disjoints des principaux")
        }
        if exercise.cues.fr.count != 3 || exercise.cues.fr.contains(where: { $0.count > ContentValidator.maxTextLength }) {
            add(.cues, "exactement 3 consignes de 90 caractères au plus")
        }
        if !(2...3).contains(exercise.mistakes.fr.count)
            || exercise.mistakes.fr.contains(where: { $0.count > ContentValidator.maxTextLength }) {
            add(.mistakes, "2 ou 3 erreurs de 90 caractères au plus")
        }
        if !ContentValidator.allowedIncrements.contains(exercise.defaultIncrementKg) {
            add(.increment, "incrément attendu : 1,25, 2,5 ou 5 kg")
        }
        if !ContentValidator.allowedRests.contains(exercise.defaultRestSeconds) {
            add(.rest, "repos attendu : 60, 90, 120 ou 180 s")
        }
        if Set(exercise.riskAreas).count != exercise.riskAreas.count {
            add(.riskAreas, "zones à risque en double")
        }
        issues += variantIssues(for: exercise)
        issues += englishIssues(for: exercise)
        issues += alternativeIssues(for: exercise, in: library)
        return issues
    }

    /// L'anglais (#95) est facultatif ; présent, il suit le français ligne à ligne, aux mêmes longueurs.
    private static func englishIssues(for exercise: Exercise) -> [ContentIssue] {
        func mismatch(_ list: LocalizedList) -> Bool {
            guard let english = list.en else { return false }
            return english.count != list.fr.count || english.contains { $0.count > ContentValidator.maxTextLength }
        }
        var issues: [ContentIssue] = []
        if mismatch(exercise.cues) {
            issues.append(ContentIssue(rule: .cues, subject: exercise.id,
                                       message: "consignes anglaises : autant que les françaises, de 90 caractères au plus"))
        }
        if mismatch(exercise.mistakes) {
            issues.append(ContentIssue(rule: .mistakes, subject: exercise.id,
                                       message: "erreurs anglaises : autant que les françaises, de 90 caractères au plus"))
        }
        return issues
    }

    /// Au plus 4 prises ou variantes ; chacune a un nom court et un effet en une phrase, en français et en anglais, et ne
    /// cite pas deux fois le même muscle.
    private static func variantIssues(for exercise: Exercise) -> [ContentIssue] {
        var messages: [String] = []
        if exercise.variants.count > ContentValidator.maxVariants {
            messages.append("\(ContentValidator.maxVariants) variantes au plus")
        }
        func isMissing(_ text: String?) -> Bool { (text ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
        for variant in exercise.variants {
            let names = [variant.name.fr, variant.name.en ?? ""]
            let effects = [variant.effect.fr, variant.effect.en ?? ""]
            if isMissing(variant.name.fr) || isMissing(variant.name.en) || isMissing(variant.effect.fr) || isMissing(variant.effect.en) {
                messages.append("variante « \(variant.name.fr) » : nom et effet fr et en obligatoires")
            }
            if names.contains(where: { $0.count > ContentValidator.maxVariantNameLength })
                || effects.contains(where: { $0.count > ContentValidator.maxTextLength }) {
                messages.append("variante « \(variant.name.fr) » : nom de 40 caractères et effet de 90 caractères au plus")
            }
            if variant.emphasis.count > 3 || Set(variant.emphasis).count != variant.emphasis.count {
                messages.append("variante « \(variant.name.fr) » : 0 à 3 muscles mis en avant, sans doublon")
            }
        }
        let names = exercise.variants.map(\.name.fr)
        if Set(names).count != names.count { messages.append("variantes en double") }
        return messages.map { ContentIssue(rule: .variants, subject: exercise.id, message: $0) }
    }

    private static func alternativeIssues(for exercise: Exercise, in library: ContentLibrary) -> [ContentIssue] {
        var messages: [String] = []
        if exercise.alternatives.count != 3 { messages.append("exactement 3 alternatives attendues") }
        if exercise.alternatives.contains(exercise.id) { messages.append("se cite lui-même") }
        if Set(exercise.alternatives).count != exercise.alternatives.count { messages.append("alternatives en double") }
        let resolved = exercise.alternatives.map { ($0, library.exercise(id: $0)) }
        let unknown = resolved.filter { $0.1 == nil }.map(\.0)
        if !unknown.isEmpty { messages.append("alternatives inconnues : \(unknown.joined(separator: ", "))") }
        let otherPattern = resolved.compactMap { id, found in found.flatMap { $0.pattern == exercise.pattern ? nil : id } }
        if !otherPattern.isEmpty { messages.append("alternatives d'un autre plan : \(otherPattern.joined(separator: ", "))") }
        return messages.map { ContentIssue(rule: .alternatives, subject: exercise.id, message: $0) }
    }
}
