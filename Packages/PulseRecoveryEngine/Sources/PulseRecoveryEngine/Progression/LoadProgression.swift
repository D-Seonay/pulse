import Foundation
import PulseDomain

/// Une série proposée pour aujourd'hui : charge et répétitions, ou durée pour un exercice tenu.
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

/// Double progression série par série (spec M4 §8.1) : la série *n* d'aujourd'hui se compare à la série *n* de la dernière fois.
///
/// Reprise d'Overload (`SPEC.md` §7.10, issue #149) :
/// - après une hausse, les répétitions sont celles qui équivalent, à la nouvelle charge, au haut de la fourchette à l'ancienne
///   (`Marzagao`), bornées à la fourchette : 80 kg × 12 → 82,5 kg × 10. Seulement pour une charge externe comptée en
///   répétitions : le poids du corps n'est pas connu, et une durée ne s'échange pas contre une charge ;
/// - un effort facile (RPE 7 ou moins sur la dernière série de travail) accélère : deux incréments au lieu d'un pour une série
///   qui monte, deux répétitions de plus pour une autre série dans la fourchette ;
/// - un effort dur (RPE au-dessus de 8) au haut de la fourchette garde la charge **une fois**, pour confirmer : si la série de
///   même rang avait déjà atteint le haut de la fourchette à la même charge la séance d'avant, elle monte normalement.
public enum LoadProgression {
    public static let maxRPEForIncrease = 8.0
    /// À ce RPE ou en dessous, sur la dernière série de travail, l'effort est facile.
    public static let easyRPE = 7.0
    /// Les incréments d'une hausse après un effort facile.
    static let easyLoadSteps = 2.0
    /// Les répétitions ajoutées après un effort facile, dans la fourchette.
    static let easyRepsStep = 2

    // swiftlint:disable function_parameter_count
    /// `lastSets` ne contient ni échauffement ni série hors ordre : la série *n* est la *n*-ième. Pour un exercice tenu, la fourchette
    /// de la routine se lit en secondes. `previousSets` : les séries de la séance d'avant `lastSets`, lues de la même façon ;
    /// elles disent si un maximum fait à un RPE dur a déjà été confirmé.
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
        /// Le RPE de la dernière série de travail quand l'effort était facile et que la hausse est permise ; sinon `nil`.
        var easyRPE: Double?
        /// Le RPE de la dernière série de travail : l'effort d'une série qui n'a pas le sien.
        var lastRPE: Double?
    }

    enum Outcome: Equatable {
        case kept
        case increased(deltaKg: Double, reached: Int)
        case assistanceAtZero(reached: Int)
        /// Le haut de la fourchette atteint à un RPE dur : même charge une fois. `weightKg` : la charge gardée (le lest pour le
        /// poids du corps), qui dit ce que la série garde.
        case confirming(reached: Int, rpe: Double, weightKg: Double?)
        /// Deux répétitions de plus après un effort facile.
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
        // L'effort d'une série : son RPE, sinon celui de la dernière série de travail.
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

    /// Vrai quand la série de même rang de la séance d'avant avait déjà atteint le haut de la fourchette à la même charge.
    private static func isConfirmed(_ before: WorkoutSet?, weightKg: Double?, range: ClosedRange<Int>, context: Context) -> Bool {
        guard let before, let reached = reachedValue(before, tracksDuration: context.tracksDuration) else { return false }
        return abs((before.actualWeightKg ?? 0) - (weightKg ?? 0)) < 0.01 && reached >= range.upperBound
    }

    /// Les répétitions après une hausse : l'équivalent du haut de la fourchette à l'ancienne charge (`Marzagao`), borné à la
    /// fourchette. Le bas de la fourchette pour une durée, un poids du corps, une assistance, une charge inconnue ou un haut de
    /// fourchette au-delà de 30.
    private static func equivalentReps(from weightKg: Double?, to next: Double, range: ClosedRange<Int>,
                                       context: Context) -> Int {
        guard context.loadKind == .external, !context.tracksDuration, let weightKg,
              let reps = Marzagao.equivalentReps(from: weightKg, reps: range.upperBound, to: next) else { return range.lowerBound }
        return min(max(reps, range.lowerBound), range.upperBound)
    }

    /// Charge de la hausse selon la nature, de `steps` incréments ; `nil` quand elle n'existe pas (charge externe jamais saisie).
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
