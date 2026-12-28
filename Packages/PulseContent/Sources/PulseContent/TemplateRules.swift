import Foundation
import PulseDomain

/// Rules specific to one program template, evaluated in the order of spec M2 §4.3.
enum TemplateRules {
    static func issues(for template: ProgramTemplate, in library: ContentLibrary) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let dayIDs = template.days.map(\.id)
        if Set(dayIDs).count != dayIDs.count {
            issues.append(ContentIssue(rule: .dayID, subject: template.id, message: "duplicate day identifiers"))
        }
        for day in template.days {
            issues += dayIssues(for: day, template: template, in: library)
        }
        let mixedIDs = Set(template.days.filter { $0.mixedCircuit != nil }.map(\.id))
        issues += weekIssues(for: template, dayIDs: Set(dayIDs), unplacedAllowed: mixedIDs)
        return issues
    }

    private static func dayIssues(for day: TemplateDay, template: ProgramTemplate, in library: ContentLibrary) -> [ContentIssue] {
        let subject = "\(template.id)/\(day.id)"
        var issues: [ContentIssue] = []
        switch day.kind {
        case .run:
            let targets = [day.run?.targetMinutes != nil, day.run?.targetKm != nil].filter { $0 }.count
            if day.run == nil || targets != 1 || !day.exercises.isEmpty {
                issues.append(ContentIssue(rule: .runTarget, subject: subject,
                                           message: "run day: a single goal, no exercise"))
            }
            if day.mixedCircuit != nil {
                issues.append(ContentIssue(rule: .mixedCircuit, subject: subject, message: "a run day has no mixed circuit"))
            }
        case .strength where day.mixedCircuit != nil:
            issues += mixedDayIssues(for: day, subject: subject, in: library)
        case .strength:
            if !(1...10).contains(day.exercises.count) || day.run != nil {
                issues.append(ContentIssue(rule: .runTarget, subject: subject,
                                           message: "strength day: 1 to 10 exercises, no run"))
            }
        }
        for exercise in day.exercises {
            issues += exerciseIssues(for: exercise, subject: "\(subject)/\(exercise.exercise)", in: library)
        }
        issues += duplicateExerciseIssues(for: day, subject: subject)
        issues += supersetIssues(for: day, subject: subject)
        return issues
    }

    /// An exercise appears only once in the same day.
    private static func duplicateExerciseIssues(for day: TemplateDay, subject: String) -> [ContentIssue] {
        let counts = Dictionary(grouping: day.exercises, by: \.exercise).filter { $0.value.count > 1 }
        return counts.keys.sorted().map {
            ContentIssue(rule: .duplicateExerciseInDay, subject: "\(subject)/\($0)",
                         message: "exercise present several times in the day")
        }
    }

    private static func exerciseIssues(for exercise: TemplateExercise, subject: String, in library: ContentLibrary) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        func add(_ rule: ContentRule, _ message: String) { issues.append(ContentIssue(rule: rule, subject: subject, message: message)) }
        let found = library.exercise(id: exercise.exercise)
        if let found {
            if found.retired { add(.templateExercise, "retired exercise") }
        } else {
            add(.templateExercise, "unknown exercise")
        }
        if !(1...6).contains(exercise.sets) { add(.templateSets, "1 to 6 sets") }
        let isTimed = found?.tracksDuration == true
        let bounds = isTimed ? durationSeconds : 1...30
        if !bounds.contains(exercise.repsMin) || exercise.repsMin > exercise.repsMax || !bounds.contains(exercise.repsMax) {
            add(.templateReps, isTimed ? "duration: 10 ≤ min ≤ max ≤ 300 s" : "1 ≤ min ≤ max ≤ 30")
        }
        if exercise.targetRPE < 6 || exercise.targetRPE > 10 || (exercise.targetRPE * 2).rounded() != exercise.targetRPE * 2 {
            add(.templateRPE, "RPE from 6 to 10 in steps of 0.5")
        }
        if !ContentValidator.allowedRests.contains(exercise.restSeconds) { add(.templateRest, "rest: 60, 90, 120 or 180 s") }
        return issues
    }

    /// For a timed exercise (plank...), `repsMin` and `repsMax` are seconds.
    static let durationSeconds = 10...300

    /// The allowed sizes of a superset: a pair, a tri-set, up to a circuit of five exercises.
    static let supersetSizes = 2...5

    /// A superset group has two to five exercises, consecutive.
    private static func supersetIssues(for day: TemplateDay, subject: String) -> [ContentIssue] {
        let groups = Dictionary(grouping: day.exercises.indices.filter { day.exercises[$0].supersetGroup != nil },
                                by: { day.exercises[$0].supersetGroup ?? 0 })
        return groups.keys.sorted().compactMap { group in
            let positions = groups[group] ?? []
            let consecutive = zip(positions, positions.dropFirst()).allSatisfy { $1 == $0 + 1 }
            guard !supersetSizes.contains(positions.count) || !consecutive else { return nil }
            return ContentIssue(rule: .superset, subject: subject,
                                message: "superset \(group): two to five consecutive exercises expected")
        }
    }

    /// The bounds of a mixed step target, by unit.
    static let mixedMeters = 10.0...5000.0
    static let mixedReps = 1...150
    static let mixedSeconds = 10...1800

    /// A mixed day: a circuit and nothing else, 1 to 8 rounds of 2 to 16 steps, at least one run and one station, known
    /// exercises, bounded targets, a load only on an external-load exercise.
    private static func mixedDayIssues(for day: TemplateDay, subject: String, in library: ContentLibrary) -> [ContentIssue] {
        guard let circuit = day.mixedCircuit else { return [] }
        var messages: [String] = []
        if !day.exercises.isEmpty || day.run != nil { messages.append("a mixed day has no exercise and no run") }
        if !MixedCircuit.roundRange.contains(circuit.rounds) { messages.append("1 to 8 rounds") }
        if !MixedCircuit.stepRange.contains(circuit.steps.count) { messages.append("2 to 16 steps") }
        if !circuit.steps.contains(where: \.isRun) { messages.append("at least one run step") }
        if circuit.steps.allSatisfy(\.isRun) { messages.append("at least one station") }
        for (index, step) in circuit.steps.enumerated() {
            messages += mixedStepMessages(for: step, in: library).map { "step \(index + 1): \($0)" }
        }
        return messages.map { ContentIssue(rule: .mixedCircuit, subject: subject, message: $0) }
    }

    private static func mixedStepMessages(for step: MixedStep, in library: ContentLibrary) -> [String] {
        var messages: [String] = []
        let found = library.exercise(id: step.exerciseID)
        if let found {
            if found.retired { messages.append("retired exercise \(step.exerciseID)") }
            if step.loadKg != nil && found.loadKind != .external { messages.append("a load needs an external-load exercise") }
        } else {
            messages.append("unknown exercise \(step.exerciseID)")
        }
        switch step.target {
        case .meters(let meters): if !mixedMeters.contains(meters) { messages.append("10 to 5000 m") }
        case .reps(let reps): if !mixedReps.contains(reps) { messages.append("1 to 150 repetitions") }
        case .seconds(let seconds): if !mixedSeconds.contains(seconds) { messages.append("10 to 1800 s") }
        }
        return messages
    }

    /// `unplacedAllowed`: the days that may stay out of the suggested week (the mixed days).
    private static func weekIssues(for template: ProgramTemplate, dayIDs: Set<String>,
                                   unplacedAllowed: Set<String>) -> [ContentIssue] {
        var issues: [ContentIssue] = []
        let week = template.suggestedWeek
        let placed = week.compactMap { $0 }
        let unknown = placed.filter { !dayIDs.contains($0) }
        let missing = dayIDs.subtracting(placed).subtracting(unplacedAllowed)
        if week.count != 7 || !unknown.isEmpty || !missing.isEmpty {
            issues.append(ContentIssue(rule: .suggestedWeek, subject: template.id,
                                       message: "7 entries, known identifiers, each day placed at least once"))
        }
        if template.sessionsPerWeek != placed.count {
            issues.append(ContentIssue(rule: .sessionsPerWeek, subject: template.id,
                                       message: "sessionsPerWeek \(template.sessionsPerWeek) ≠ \(placed.count) placed days"))
        }
        return issues
    }
}
