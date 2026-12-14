import Foundation
import PulseDomain

/// Ce qui ne va pas dans les paramètres d'un exercice de routine.
public enum RoutineIssue: Sendable, Equatable {
    case sets
    case reps
    case rpe
    case rest
    /// Le nombre de fourchettes par série diffère de `sets`, ou l'une d'elles est inversée.
    case setTargets
}

/// Les bornes que l'éditeur de routine impose aux paramètres d'un exercice (spec M4 §12).
public enum RoutineRules {
    public static let sets = 1...10
    public static let reps = 1...30
    /// Les bornes d'un exercice tenu, en secondes : de 5 s de gainage à 90 min de cardio.
    public static let seconds = 5...5_400
    public static let rpe = 6.0...10.0
    public static let rpeStep = 0.5
    public static let rest = 0...300
    public static let restStep = 15
    /// L'effort global ressenti d'une séance, de 1 à 10 par point : le récap le demande, la correction d'une séance le reprend.
    /// Le RPE d'une série suit `rpe` et `rpeStep`.
    public static let overallRPE = 1...10

    /// Les problèmes de `exercise`, dans l'ordre séries, répétitions, RPE, repos, fourchettes par série.
    /// Une fourchette inversée est signalée sans jamais passer par `repRange(forSet:)`, qui planterait.
    public static func issues(in exercise: RoutineExercise, tracksDuration: Bool) -> [RoutineIssue] {
        var issues: [RoutineIssue] = []
        if !sets.contains(exercise.sets) { issues.append(.sets) }
        let bounds = tracksDuration ? seconds : reps
        if exercise.repsMin > exercise.repsMax || !bounds.contains(exercise.repsMin) || !bounds.contains(exercise.repsMax) {
            issues.append(.reps)
        }
        if !rpe.contains(exercise.targetRPE) || !isMultiple(exercise.targetRPE, of: rpeStep) { issues.append(.rpe) }
        if !rest.contains(exercise.restSeconds) || !exercise.restSeconds.isMultiple(of: restStep) { issues.append(.rest) }
        if let targets = exercise.setTargets, targets.count != exercise.sets || targets.contains(where: { $0.repsMin > $0.repsMax }) {
            issues.append(.setTargets)
        }
        return issues
    }

    /// Ce que Pulse donne à un exercice ajouté sans plan : 3 séries de 8 à 12 répétitions, 3 séries de 30 à 60 s pour un exercice
    /// tenu, une série de 10 à 20 min pour une machine de cardio.
    public static func defaultTarget(for info: ExerciseInfo?) -> (sets: Int, range: ClosedRange<Int>) {
        if info?.pattern.isCardio == true { return (1, 600...1_200) }
        return (3, RoutineEditor.defaultRange(tracksDuration: info?.tracksDuration ?? false))
    }

    /// `seconds` arrondi au pas de `restStep` et ramené dans `rest` : le repos par défaut d'un exercice (jusqu'à 600 s pour un
    /// exercice perso) devient un repos de routine qui s'enregistre tel quel.
    public static func routineRest(_ seconds: Int) -> Int {
        let stepped = Int((Double(seconds) / Double(restStep)).rounded()) * restStep
        return min(max(stepped, rest.lowerBound), rest.upperBound)
    }

    private static func isMultiple(_ value: Double, of step: Double) -> Bool {
        let steps = value / step
        return abs(steps - steps.rounded()) < 1e-9
    }
}
