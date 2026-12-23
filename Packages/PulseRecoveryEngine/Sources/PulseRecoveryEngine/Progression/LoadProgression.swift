import Foundation
import PulseDomain

/// A set suggested for today: load and reps, or duration for a held exercise.
public struct ProposedSet: Sendable, Equatable, Codable {
    public var weightKg: Double?
    public var reps: Int?
    public var durationSeconds: Int?
    public var isIncrease: Bool

    public init(weightKg: Double? = nil, reps: Int? = nil, durationSeconds: Int? = nil, isIncrease: Bool = false) {
        self.weightKg = weightKg
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.isIncrease = isIncrease
    }
}

public struct ExerciseProposal: Sendable, Equatable {
    public var sets: [ProposedSet]
    public var loadAdjustment: SessionAdjustment?

    public init(sets: [ProposedSet], loadAdjustment: SessionAdjustment? = nil) {
        self.sets = sets
        self.loadAdjustment = loadAdjustment
    }
}

/// Double progression set by set (spec M4 §8.1): set *n* of today is compared to set *n* of last time.
///
/// Taken from Overload (`SPEC.md` §7.10, issue #149):
/// - after an increase, the reps are those equivalent, at the new load, to the top of the range at the old one
///   (`Marzagao`), bounded to the range: 80 kg × 12 → 82.5 kg × 10. Only for an external load counted in
///   reps: bodyweight is not known, and a duration cannot be traded for a load;
/// - an easy effort (RPE 7 or less on the last working set) speeds up: two increments instead of one for a set
///   that goes up, two more reps for another set within the range;
/// - a hard effort (RPE above 8) at the top of the range keeps the load **once**, to confirm: if the set of
///   the same rank had already reached the top of the range at the same load the session before, it goes up normally.
public enum LoadProgression {
    public static let maxRPEForIncrease = 8.0
    /// At this RPE or below, on the last working set, the effort is easy.
    public static let easyRPE = 7.0
    /// The increments of an increase after an easy effort.
    static let easyLoadSteps = 2.0
    /// The reps added after an easy effort, within the range.
    static let easyRepsStep = 2

    // swiftlint:disable function_parameter_count
    /// `lastSets` contains no warmup and no out-of-order set: set *n* is the *n*-th. For a held exercise, the routine's range
    /// is read in seconds. `previousSets`: the sets of the session before `lastSets`, read the same way; they say
    /// whether a max done at a hard RPE has already been confirmed.
    public static func propose(exercise: RoutineExercise, name: String, loadKind: LoadKind, tracksDuration: Bool,
                               lastSets: [WorkoutSet], incrementKg: Double, rounding: WeightRounding,
                               policy: ProgressionPolicy, previousSets: [WorkoutSet] = []) -> ExerciseProposal {
        let lastRPE = lastSets.last { $0.setType == .working || $0.setType == .failure }?.rpe
        let easyRPE = policy.allowsIncrease && !tracksDuration ? lastRPE.flatMap { $0 <= Self.easyRPE ? $0 : nil } : nil
        let context = Context(loadKind: loadKind, tracksDuration: tracksDuration, incrementKg: incrementKg, rounding: rounding,
                              policy: policy, easyRPE: easyRPE, lastRPE: lastRPE)
        var sets: [ProposedSet] = []
        var outcomes: [Outcome] = []
        for index in 0..<max(0, exercise.sets) {
            let (set, outcome) = proposeSet(range: exercise.repRange(forSet: index), reference: lastSets[safe: index] ?? lastSets.last,
                                            before: previousSets[safe: index] ?? previousSets.last, context: context)
            sets.append(set)
            outcomes.append(outcome)
        }
        return ExerciseProposal(sets: sets, loadAdjustment: LoadAdjustmentText.adjustment(name: name, outcomes: outcomes, context: context))
    }
    // swiftlint:enable function_parameter_count

    struct Context {
        var loadKind: LoadKind
        var tracksDuration: Bool
        var incrementKg: Double
        var rounding: WeightRounding
        var policy: ProgressionPolicy
        /// The RPE of the last working set when the effort was easy and the increase is allowed; otherwise `nil`.
        var easyRPE: Double?
        /// The RPE of the last working set: the effort of a set that has none of its own.
        var lastRPE: Double?
    }

    enum Outcome: Equatable {
        case kept
        case increased(deltaKg: Double, reached: Int)
        case assistanceAtZero(reached: Int)
        /// The top of the range reached at a hard RPE: same load once. `weightKg`: the load kept (the added weight for
        /// bodyweight), which says what the set keeps.
        case confirming(reached: Int, rpe: Double, weightKg: Double?)
        /// Two more reps after an easy effort.
        case easyReps
    }

    private static func proposeSet(range: ClosedRange<Int>, reference: WorkoutSet?, before: WorkoutSet?,
                                   context: Context) -> (ProposedSet, Outcome) {
        guard let reference, let reached = reachedValue(reference, tracksDuration: context.tracksDuration) else {
            return (proposed(weightKg: nil, value: range.lowerBound, context: context), .kept)
        }
        let previousWeight = reference.actualWeightKg
        let keptWeight = context.loadKind == .assisted ? (previousWeight ?? 0) : previousWeight
        let atTop = context.policy.allowsIncrease && reached >= range.upperBound
        // The effort of a set: its RPE, otherwise that of the last working set.
        let effort = reference.rpe ?? context.lastRPE
        let isHard = (effort ?? 0) > maxRPEForIncrease
        if atTop, isHard, let effort, !isConfirmed(before, weightKg: previousWeight, range: range, context: context) {
            return (proposed(weightKg: keptWeight, value: range.upperBound, context: context),
                    .confirming(reached: reached, rpe: effort, weightKg: keptWeight))
        }
        let isEasy = context.easyRPE != nil && !isHard
        if atTop, context.loadKind == .assisted, (previousWeight ?? 0) <= 0 {
            return (proposed(weightKg: 0, value: reached + 1, context: context), .assistanceAtZero(reached: reached))
        }
        if atTop, let next = nextWeight(after: previousWeight, steps: isEasy ? easyLoadSteps : 1, context: context) {
            let reps = equivalentReps(from: previousWeight, to: next, range: range, context: context)
            return (proposed(weightKg: next, value: reps, isIncrease: true, context: context),
                    .increased(deltaKg: abs(next - (previousWeight ?? 0)), reached: reached))
        }
        guard context.policy.allowsIncrease else {
            return (proposed(weightKg: keptWeight, value: reached, context: context), .kept)
        }
        let accelerates = isEasy && reached >= range.lowerBound && reached + 1 < range.upperBound
        let value = min(reached + (accelerates ? easyRepsStep : 1), range.upperBound)
        return (proposed(weightKg: keptWeight, value: value, context: context), accelerates ? .easyReps : .kept)
    }

    /// True when the set of the same rank in the session before had already reached the top of the range at the same load.
    private static func isConfirmed(_ before: WorkoutSet?, weightKg: Double?, range: ClosedRange<Int>, context: Context) -> Bool {
        guard let before, let reached = reachedValue(before, tracksDuration: context.tracksDuration) else { return false }
        return abs((before.actualWeightKg ?? 0) - (weightKg ?? 0)) < 0.01 && reached >= range.upperBound
    }

    /// The reps after an increase: the equivalent of the top of the range at the old load (`Marzagao`), bounded to the
    /// range. The bottom of the range for a duration, a bodyweight, an assistance, an unknown load or a top of
    /// range beyond 30.
    private static func equivalentReps(from weightKg: Double?, to next: Double, range: ClosedRange<Int>,
                                       context: Context) -> Int {
        guard context.loadKind == .external, !context.tracksDuration, let weightKg,
              let reps = Marzagao.equivalentReps(from: weightKg, reps: range.upperBound, to: next) else { return range.lowerBound }
        return min(max(reps, range.lowerBound), range.upperBound)
    }

    /// Load of the increase by kind, of `steps` increments; `nil` when it does not exist (external load never entered).
    private static func nextWeight(after weightKg: Double?, steps: Double, context: Context) -> Double? {
        let increment = context.incrementKg * steps
        switch context.loadKind {
        case .external:
            guard let weightKg else { return nil }
            return PlateRounding.nextLoad(after: weightKg, increment: increment, rounding: context.rounding)
        case .bodyweight:
            return (weightKg ?? 0) + increment
        case .assisted:
            return max(0, (weightKg ?? 0) - increment)
        }
    }

    private static func reachedValue(_ set: WorkoutSet, tracksDuration: Bool) -> Int? {
        tracksDuration ? set.durationSeconds : set.actualReps
    }

    private static func proposed(weightKg: Double?, value: Int, isIncrease: Bool = false, context: Context) -> ProposedSet {
        ProposedSet(weightKg: weightKg, reps: context.tracksDuration ? nil : value,
                    durationSeconds: context.tracksDuration ? value : nil, isIncrease: isIncrease)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
