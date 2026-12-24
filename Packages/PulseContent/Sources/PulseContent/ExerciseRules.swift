import Foundation
import PulseDomain

/// Rules specific to one exercise, evaluated in the order of spec M2 §4.1.
enum ExerciseRules {
    static func issues(for exercise: Exercise, in library: ContentLibrary) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        func add(_ rule: ContentRule, _ message: String) {
            issues.append(ContentIssue(rule: rule, subject: exercise.id, message: message))
        }
        if !ContentValidator.isValidID(exercise.id) {
            add(.idFormat, "identifier expected in ASCII kebab-case")
        }
        if exercise.name.fr.trimmingCharacters(in: .whitespaces).isEmpty
            || (exercise.name.en ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
            add(.nameMissing, "fr and en names required")
        }
        if !(1...3).contains(exercise.primaryMuscles.count) || Set(exercise.primaryMuscles).count != exercise.primaryMuscles.count {
            add(.primaryMuscles, "1 to 3 primary muscles without duplicates")
        }
        if exercise.secondaryMuscles.count > 4 || !Set(exercise.secondaryMuscles).isDisjoint(with: exercise.primaryMuscles) {
            add(.secondaryMuscles, "0 to 4 stabilizers, disjoint from the primary ones")
        }
        if exercise.cues.fr.count != 3 || exercise.cues.fr.contains(where: { $0.count > ContentValidator.maxTextLength }) {
            add(.cues, "exactly 3 cues of 90 characters at most")
        }
        if !(2...3).contains(exercise.mistakes.fr.count)
            || exercise.mistakes.fr.contains(where: { $0.count > ContentValidator.maxTextLength }) {
            add(.mistakes, "2 or 3 mistakes of 90 characters at most")
        }
        if !ContentValidator.allowedIncrements.contains(exercise.defaultIncrementKg) {
            add(.increment, "increment expected: 1.25, 2.5 or 5 kg")
        }
        if !ContentValidator.allowedRests.contains(exercise.defaultRestSeconds) {
            add(.rest, "rest expected: 60, 90, 120 or 180 s")
        }
        if Set(exercise.riskAreas).count != exercise.riskAreas.count {
            add(.riskAreas, "duplicate risk areas")
        }
        issues += variantIssues(for: exercise)
        issues += englishIssues(for: exercise)
        issues += alternativeIssues(for: exercise, in: library)
        return issues
    }

    /// English (#95) is optional; when present, it follows the French line by line, with the same lengths.
    private static func englishIssues(for exercise: Exercise) -> [ContentIssue] {
        func mismatch(_ list: LocalizedList) -> Bool {
            guard let english = list.en else { return false }
            return english.count != list.fr.count || english.contains { $0.count > ContentValidator.maxTextLength }
        }
        var issues: [ContentIssue] = []
        if mismatch(exercise.cues) {
            issues.append(ContentIssue(rule: .cues, subject: exercise.id,
                                       message: "English cues: as many as the French ones, of 90 characters at most"))
        }
        if mismatch(exercise.mistakes) {
            issues.append(ContentIssue(rule: .mistakes, subject: exercise.id,
                                       message: "English mistakes: as many as the French ones, of 90 characters at most"))
        }
        return issues
    }

    /// At most 4 grips or variants; each has a short name and a one-sentence effect, in French and in English, and does not
    /// mention the same muscle twice.
    private static func variantIssues(for exercise: Exercise) -> [ContentIssue] {
        var messages: [String] = []
        if exercise.variants.count > ContentValidator.maxVariants {
            messages.append("\(ContentValidator.maxVariants) variants at most")
        }
        func isMissing(_ text: String?) -> Bool { (text ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
        for variant in exercise.variants {
            let names = [variant.name.fr, variant.name.en ?? ""]
            let effects = [variant.effect.fr, variant.effect.en ?? ""]
            if isMissing(variant.name.fr) || isMissing(variant.name.en) || isMissing(variant.effect.fr) || isMissing(variant.effect.en) {
                messages.append("variant « \(variant.name.fr) »: fr and en name and effect required")
            }
            if names.contains(where: { $0.count > ContentValidator.maxVariantNameLength })
                || effects.contains(where: { $0.count > ContentValidator.maxTextLength }) {
                messages.append("variant « \(variant.name.fr) »: name of 40 characters and effect of 90 characters at most")
            }
            if variant.emphasis.count > 3 || Set(variant.emphasis).count != variant.emphasis.count {
                messages.append("variant « \(variant.name.fr) »: 0 to 3 highlighted muscles, without duplicates")
            }
        }
        let names = exercise.variants.map(\.name.fr)
        if Set(names).count != names.count { messages.append("duplicate variants") }
        return messages.map { ContentIssue(rule: .variants, subject: exercise.id, message: $0) }
    }

    private static func alternativeIssues(for exercise: Exercise, in library: ContentLibrary) -> [ContentIssue] {
        var messages: [String] = []
        if exercise.alternatives.count != 3 { messages.append("exactly 3 alternatives expected") }
        if exercise.alternatives.contains(exercise.id) { messages.append("lists itself") }
        if Set(exercise.alternatives).count != exercise.alternatives.count { messages.append("duplicate alternatives") }
        let resolved = exercise.alternatives.map { ($0, library.exercise(id: $0)) }
        let unknown = resolved.filter { $0.1 == nil }.map(\.0)
        if !unknown.isEmpty { messages.append("unknown alternatives: \(unknown.joined(separator: ", "))") }
        let otherPattern = resolved.compactMap { id, found in found.flatMap { $0.pattern == exercise.pattern ? nil : id } }
        if !otherPattern.isEmpty { messages.append("alternatives from another pattern: \(otherPattern.joined(separator: ", "))") }
        return messages.map { ContentIssue(rule: .alternatives, subject: exercise.id, message: $0) }
    }
}
