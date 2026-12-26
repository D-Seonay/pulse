import Foundation
import PulseDomain

/// The content validation rules (spec M2 §4.1 and §4.3).
public enum ContentRule: String, Sendable, CaseIterable {
    case exerciseCount
    case idFormat
    case duplicateID
    case nameMissing
    case primaryMuscles
    case secondaryMuscles
    case cues
    case mistakes
    case increment
    case rest
    case alternatives
    case riskAreas
    case variants
    case patternPopulation
    case templateExercise
    case templateSets
    case templateReps
    case templateRPE
    case templateRest
    case superset
    case duplicateExerciseInDay
    case runTarget
    case suggestedWeek
    case sessionsPerWeek
    case dayID
    case hevyNames
    case illustration
    case mixedCircuit
}

/// A content issue, with the identifier concerned and a readable message.
public struct ContentIssue: Sendable, Equatable, CustomStringConvertible {
    public let rule: ContentRule
    public let subject: String
    public let message: String

    public init(rule: ContentRule, subject: String, message: String) {
        self.rule = rule
        self.subject = subject
        self.message = message
    }

    public var description: String { "[\(rule.rawValue)] \(subject): \(message)" }
}

/// Validates a whole library and returns all the issues at once.
public enum ContentValidator {
    static let expectedExerciseCount = 108
    static let minimumPerPattern = 4
    static let allowedIncrements: Set<Double> = [1.25, 2.5, 5]
    static let allowedRests: Set<Int> = [60, 90, 120, 180]
    static let maxTextLength = 90
    static let maxVariantNameLength = 40
    static let maxVariants = 4
    static func isValidID(_ id: String) -> Bool {
        id.wholeMatch(of: /^[a-z0-9]+(-[a-z0-9]+)*$/) != nil
    }

    public static func issues(in library: ContentLibrary) -> [ContentIssue] {
        issues(in: library, ignoring: [])
    }

    public static func issues(in library: ContentLibrary, ignoring: Set<ContentRule>) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        if library.exercises.count != expectedExerciseCount {
            issues.append(ContentIssue(rule: .exerciseCount, subject: "catalog",
                                       message: "\(library.exercises.count) exercises instead of \(expectedExerciseCount)"))
        }
        var seen = Set<String>()
        for exercise in library.exercises {
            if !seen.insert(exercise.id).inserted {
                issues.append(ContentIssue(rule: .duplicateID, subject: exercise.id, message: "duplicate identifier"))
            }
            issues += ExerciseRules.issues(for: exercise, in: library)
        }
        issues += patternPopulationIssues(in: library)
        issues += hevyNameIssues(in: library)
        issues += IllustrationRules.issues(in: library)
        for template in library.programTemplates {
            issues += TemplateRules.issues(for: template, in: library)
        }
        return issues.filter { !ignoring.contains($0.rule) }
    }

    /// Every target of the Hevy names table exists and is not retired.
    private static func hevyNameIssues(in library: ContentLibrary) -> [ContentIssue] {
        library.hevyNames.sorted { $0.key < $1.key }.compactMap { name, id in
            guard let target = library.exercise(id: id) else {
                return ContentIssue(rule: .hevyNames, subject: name, message: "unknown target: \(id)")
            }
            return target.retired ? ContentIssue(rule: .hevyNames, subject: name, message: "retired target: \(id)") : nil
        }
    }

    /// Every pattern used by at least one exercise must have at least 4 that are not retired.
    private static func patternPopulationIssues(in library: ContentLibrary) -> [ContentIssue] {
        let active = Dictionary(grouping: library.activeExercises, by: \.pattern)
        return MovementPattern.allCases.compactMap { pattern in
            guard library.exercises.contains(where: { $0.pattern == pattern }) else { return nil }
            let count = active[pattern]?.count ?? 0
            guard count < minimumPerPattern else { return nil }
            return ContentIssue(rule: .patternPopulation, subject: pattern.rawValue,
                                message: "\(count) exercise(s), minimum \(minimumPerPattern)")
        }
    }
}
