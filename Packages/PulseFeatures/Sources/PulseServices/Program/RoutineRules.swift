import Foundation
import PulseDomain

/// What is wrong with the parameters of a routine exercise.
public enum RoutineIssue: Sendable, Equatable {
    case sets
    case reps
    case rpe
    case rest
    /// The number of per-set ranges differs from `sets`, or one of them is inverted.
    case setTargets
}

/// The bounds the routine editor imposes on an exercise's parameters (spec M4 §12).
public enum RoutineRules {
    public static let sets = 1...10
    public static let reps = 1...30
    /// The bounds of a held exercise, in seconds: from 5 s of planking to 90 min of cardio.
    public static let seconds = 5...5_400
    public static let rpe = 6.0...10.0
    public static let rpeStep = 0.5
    public static let rest = 0...300
    public static let restStep = 15
    /// The overall effort felt for a session, from 1 to 10 by step: the recap asks for it, the session correction reuses it.
    /// A set's RPE follows `rpe` and `rpeStep`.
    public static let overallRPE = 1...10

    /// The problems of `exercise`, in the order sets, reps, RPE, rest, per-set ranges.
    /// An inverted range is reported without ever going through `repRange(forSet:)`, which would crash.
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

    /// What Pulse gives an exercise added without a plan: 3 sets of 8 to 12 reps, 3 sets of 30 to 60 s for a held exercise,
    /// one set of 10 to 20 min for a cardio machine.
    public static func defaultTarget(for info: ExerciseInfo?) -> (sets: Int, range: ClosedRange<Int>) {
        if info?.pattern.isCardio == true { return (1, 600...1_200) }
        return (3, RoutineEditor.defaultRange(tracksDuration: info?.tracksDuration ?? false))
    }

    /// `seconds` rounded to the `restStep` and clamped into `rest`: an exercise's default rest (up to 600 s for a custom
    /// exercise) becomes a routine rest that saves as is.
    public static func routineRest(_ seconds: Int) -> Int {
        let stepped = Int((Double(seconds) / Double(restStep)).rounded()) * restStep
        return min(max(stepped, rest.lowerBound), rest.upperBound)
    }

    private static func isMultiple(_ value: Double, of step: Double) -> Bool {
        let steps = value / step
        return abs(steps - steps.rounded()) < 1e-9
    }
}
