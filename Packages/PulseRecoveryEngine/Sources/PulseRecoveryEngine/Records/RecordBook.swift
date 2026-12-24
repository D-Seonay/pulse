import Foundation
import PulseDomain

/// Computes personal records from the session history (spec M4 §8.2).
public enum RecordBook {
    /// The tiers of « meilleure charge à N reps », in the sense « à au moins N reps »: 100 kg × 6 counts for 1, 3 and 5.
    public static let repTiers = [1, 3, 5, 8, 10, 12]

    public struct Result: Sendable, Equatable {
        /// The recorded records (`PersonalRecord`): max load, estimated 1RM and reps at a load.
        public var records: [PersonalRecord]
        public var recordSetIDs: Set<UUID>
        /// The criteria beaten session by session, from oldest to most recent, tiers included. Recomputed each time
        /// from the history, they are not stored: an older version of the app on another device
        /// would not know how to read a new kind of record.
        public var sessionRecords: [SessionRecords]

        public init(records: [PersonalRecord] = [], recordSetIDs: Set<UUID> = [], sessionRecords: [SessionRecords] = []) {
            self.records = records
            self.recordSetIDs = recordSetIDs
            self.sessionRecords = sessionRecords
        }
    }

    /// A value that exceeds (or founds) an exercise's record in a session.
    private struct Finding {
        var kind: RecordKind
        var value: Double
        var weightKg: Double
        var set: WorkoutSet
    }

    /// The best values of an exercise's previous sessions.
    private struct History {
        var maxWeight: Double?
        var oneRepMax: Double?
        var repsAtWeight: [Double: Int] = [:]
        /// The best load at at least N reps, per `repTiers` tier.
        var weightAtReps: [Int: Double] = [:]
    }

    public static func compute(sessions: [WorkoutSession], loadKind: (ExerciseReference) -> LoadKind, now: Date) -> Result {
        let ordered = sessions
            .filter { $0.status == .completed || $0.status == .abandoned }
            .sorted { $0.startedAt < $1.startedAt }
        var histories: [ExerciseReference: History] = [:]
        var result = Result()
        for session in ordered {
            for (exercise, sets) in groupedByExercise(session.sets) {
                let kind = loadKind(exercise)
                let prior = histories[exercise]
                let found = findings(in: sets, kind: kind, prior: prior)
                for finding in found {
                    result.records.append(record(for: finding, in: session, now: now))
                    if prior != nil { result.recordSetIDs.insert(finding.set.id) }
                }
                if let prior {
                    let beaten = beatenCriteria(found, in: sets, kind: kind, prior: prior)
                    if !beaten.isEmpty {
                        result.sessionRecords.append(SessionRecords(
                            sessionID: session.id, date: session.startedAt, exercise: exercise,
                            exerciseName: sets.first?.exerciseName ?? "", beaten: beaten))
                    }
                }
                histories[exercise] = merged(prior, with: sets, kind: kind)
            }
        }
        return result
    }

    private static func record(for finding: Finding, in session: WorkoutSession, now: Date) -> PersonalRecord {
        PersonalRecord(exercise: finding.set.exercise, exerciseName: finding.set.exerciseName, kind: finding.kind,
                       value: finding.value, weightKg: finding.weightKg, date: session.startedAt, sessionID: session.id,
                       setID: finding.set.id, createdAt: now, updatedAt: now)
    }

    /// Counted sets (no warmup, with reps), grouped by exercise in session order.
    private static func groupedByExercise(_ sets: [WorkoutSet]) -> [(ExerciseReference, [WorkoutSet])] {
        var order: [ExerciseReference] = []
        var groups: [ExerciseReference: [WorkoutSet]] = [:]
        for set in sets.sorted(by: { $0.order < $1.order }) where set.setType != .warmup && (set.actualReps ?? 0) > 0 {
            if groups[set.exercise] == nil { order.append(set.exercise) }
            groups[set.exercise, default: []].append(set)
        }
        return order.map { ($0, groups[$0] ?? []) }
    }

    /// The load a set counts on: positive for external load, added weight (or zero) otherwise. To the hundredth of a kilo: a
    /// load in pounds typed on the keyboard (150 lb, 68.0389 kg) and the same one suggested by the engine (68.04 kg) are a single
    /// load, not two rep lines nor a record by a gram (issue #196). Two distinct feasible loads stay
    /// distinct: a quarter pound is eleven hundredths of a kilo.
    private static func weight(of set: WorkoutSet, kind: LoadKind) -> Double? {
        let weight = PlateRounding.cents(set.actualWeightKg ?? 0)
        switch kind {
        case .external: return weight > 0 ? weight : nil
        case .bodyweight, .assisted: return weight
        }
    }

    private static func findings(in sets: [WorkoutSet], kind: LoadKind, prior: History?) -> [Finding] {
        var found: [Finding] = []
        if kind == .external {
            found += maxWeightFinding(in: sets, prior: prior)
            found += oneRepMaxFinding(in: sets, prior: prior)
        }
        if let prior {
            found += repsAtWeightFindings(in: sets, kind: kind, prior: prior)
        }
        return found
    }

    private static func maxWeightFinding(in sets: [WorkoutSet], prior: History?) -> [Finding] {
        var best: Finding?
        for set in sets {
            guard let weight = weight(of: set, kind: .external), weight > (best?.value ?? 0) else { continue }
            best = Finding(kind: .maxWeight, value: weight, weightKg: weight, set: set)
        }
        guard let best, best.value > (prior?.maxWeight ?? 0) else { return [] }
        return [best]
    }

    private static func oneRepMaxFinding(in sets: [WorkoutSet], prior: History?) -> [Finding] {
        var best: Finding?
        for set in sets {
            guard let weight = weight(of: set, kind: .external), let reps = set.actualReps,
                  let estimate = OneRepMax.brzycki(weightKg: weight, reps: reps), estimate > (best?.value ?? 0) else { continue }
            best = Finding(kind: .estimatedOneRepMax, value: estimate, weightKg: weight, set: set)
        }
        guard let best, best.value > (prior?.oneRepMax ?? 0) else { return [] }
        return [best]
    }

    /// One line per load already done in a previous session, when the reps exceed the best of then.
    private static func repsAtWeightFindings(in sets: [WorkoutSet], kind: LoadKind, prior: History) -> [Finding] {
        bestRepsByWeight(in: sets, kind: kind)
            .sorted { $0.key < $1.key }
            .compactMap { weight, set in
                guard let reps = set.actualReps, let previous = prior.repsAtWeight[weight], reps > previous else { return nil }
                return Finding(kind: .repsAtWeight, value: Double(reps), weightKg: weight, set: set)
            }
    }

    private static func bestRepsByWeight(in sets: [WorkoutSet], kind: LoadKind) -> [Double: WorkoutSet] {
        var best: [Double: WorkoutSet] = [:]
        for set in sets {
            guard let weight = weight(of: set, kind: kind), let reps = set.actualReps else { continue }
            if reps > (best[weight]?.actualReps ?? 0) { best[weight] = set }
        }
        return best
    }

    private static func merged(_ prior: History?, with sets: [WorkoutSet], kind: LoadKind) -> History {
        var history = prior ?? History()
        for set in sets {
            guard let weight = weight(of: set, kind: kind), let reps = set.actualReps else { continue }
            history.repsAtWeight[weight] = max(history.repsAtWeight[weight] ?? 0, reps)
            guard kind == .external else { continue }
            history.maxWeight = max(history.maxWeight ?? 0, weight)
            for tier in repTiers where reps >= tier {
                history.weightAtReps[tier] = max(history.weightAtReps[tier] ?? 0, weight)
            }
            if let estimate = OneRepMax.brzycki(weightKg: weight, reps: reps) {
                history.oneRepMax = max(history.oneRepMax ?? 0, estimate)
            }
        }
        return history
    }

    // MARK: - Session-by-session records

    /// The criteria a session beats on an exercise already done before: max load, estimated 1RM, rep tiers (external
    /// load; not tier 1 when the max load is beaten at the same value), then reps at a load already done.
    /// Each criterion keeps the session's best value and the best result before the session, even if it was beaten
    /// several times in the session. Equaling is not beating. `found`: the session's records, already computed.
    private static func beatenCriteria(_ found: [Finding], in sets: [WorkoutSet], kind: LoadKind,
                                       prior: History) -> [BeatenCriterion] {
        var beaten: [BeatenCriterion] = []
        if let best = found.first(where: { $0.kind == .maxWeight }) {
            beaten.append(criterion(.maxWeight, best, previous: prior.maxWeight))
        }
        if let best = found.first(where: { $0.kind == .estimatedOneRepMax }) {
            beaten.append(criterion(.estimatedOneRepMax, best, previous: prior.oneRepMax))
        }
        if kind == .external {
            let tiers = bestWeightByTier(in: sets)
            let maxWeight = beaten.first { $0.criterion == .maxWeight }?.value
            for tier in repTiers {
                guard let best = tiers[tier], best.value > (prior.weightAtReps[tier] ?? 0) else { continue }
                // « À 1 rep » repeats the max load beaten at the same value: a single line is enough.
                if tier == 1, best.value == maxWeight { continue }
                beaten.append(criterion(.weightAtReps(tier), best, previous: prior.weightAtReps[tier]))
            }
        }
        for finding in found where finding.kind == .repsAtWeight {
            beaten.append(criterion(.repsAtWeight(finding.weightKg), finding,
                                    previous: prior.repsAtWeight[finding.weightKg].map(Double.init)))
        }
        return beaten
    }

    /// Per tier, the heaviest set at at least this number of reps; on a tie, the first.
    private static func bestWeightByTier(in sets: [WorkoutSet]) -> [Int: Finding] {
        var best: [Int: Finding] = [:]
        for set in sets {
            guard let weight = weight(of: set, kind: .external), let reps = set.actualReps else { continue }
            for tier in repTiers where reps >= tier && weight > (best[tier]?.value ?? 0) {
                best[tier] = Finding(kind: .maxWeight, value: weight, weightKg: weight, set: set)
            }
        }
        return best
    }

    private static func criterion(_ criterion: RecordCriterion, _ finding: Finding, previous: Double?) -> BeatenCriterion {
        BeatenCriterion(criterion: criterion, value: finding.value, previous: previous.flatMap { $0 > 0 ? $0 : nil },
                        weightKg: finding.weightKg, reps: finding.set.actualReps ?? 0, setID: finding.set.id)
    }
}

/// A record criterion, in the order it is displayed: the first one beaten in a session is its main criterion.
public enum RecordCriterion: Sendable, Hashable {
    case maxWeight
    case estimatedOneRepMax
    /// The best load at at least N reps (`RecordBook.repTiers`).
    case weightAtReps(Int)
    /// The most reps at a load (an added weight or an assistance outside external load; 0 at bodyweight).
    case repsAtWeight(Double)
}

/// A criterion beaten in a session: the session's best value (kilos, or reps for `repsAtWeight`) and the best result
/// before the session, `nil` when there was none (« 🏆 nouveau »).
public struct BeatenCriterion: Sendable, Equatable {
    public var criterion: RecordCriterion
    public var value: Double
    public var previous: Double?
    /// The set that gives the value: its load and its reps.
    public var weightKg: Double
    public var reps: Int
    public var setID: UUID

    public init(criterion: RecordCriterion, value: Double, previous: Double?, weightKg: Double, reps: Int, setID: UUID) {
        self.criterion = criterion
        self.value = value
        self.previous = previous
        self.weightKg = weightKg
        self.reps = reps
        self.setID = setID
    }

    /// The gap with the best result before the session; `nil` without a previous result.
    public var gain: Double? { previous.map { value - $0 } }
}

/// The criteria beaten by a session on an exercise, the main one first.
public struct SessionRecords: Sendable, Equatable, Identifiable {
    public var sessionID: UUID
    public var date: Date
    public var exercise: ExerciseReference
    public var exerciseName: String
    public var beaten: [BeatenCriterion]

    public var id: String { "\(sessionID.uuidString)-\(exercise)" }

    public init(sessionID: UUID, date: Date, exercise: ExerciseReference, exerciseName: String, beaten: [BeatenCriterion]) {
        self.sessionID = sessionID
        self.date = date
        self.exercise = exercise
        self.exerciseName = exerciseName
        self.beaten = beaten
    }
}
