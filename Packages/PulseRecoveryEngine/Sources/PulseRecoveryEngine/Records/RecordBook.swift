import Foundation
import PulseDomain

/// Calcule les records personnels depuis l'historique des séances (spec M4 §8.2).
public enum RecordBook {
    /// Les paliers de « meilleure charge à N reps », au sens « à au moins N reps » : 100 kg × 6 compte pour 1, 3 et 5.
    public static let repTiers = [1, 3, 5, 8, 10, 12]

    public struct Result: Sendable, Equatable {
        /// Les records enregistrés (`PersonalRecord`) : charge max, 1RM estimé et répétitions à une charge.
        public var records: [PersonalRecord]
        public var recordSetIDs: Set<UUID>
        /// Les critères battus séance par séance, du plus ancien au plus récent, paliers compris. Recalculés à chaque fois
        /// depuis l'historique, ils ne sont pas enregistrés : une version plus ancienne de l'app sur un autre appareil ne
        /// saurait pas lire un nouveau genre de record.
        public var sessionRecords: [SessionRecords]

        public init(records: [PersonalRecord] = [], recordSetIDs: Set<UUID> = [], sessionRecords: [SessionRecords] = []) {
            self.records = records
            self.recordSetIDs = recordSetIDs
            self.sessionRecords = sessionRecords
        }
    }

    /// Une valeur qui dépasse (ou fonde) le record d'un exercice dans une séance.
    private struct Finding {
        var kind: RecordKind
        var value: Double
        var weightKg: Double
        var set: WorkoutSet
    }

    /// Les meilleures valeurs des séances précédentes d'un exercice.
    private struct History {
        var maxWeight: Double?
        var oneRepMax: Double?
        var repsAtWeight: [Double: Int] = [:]
        /// La meilleure charge à au moins N répétitions, par palier de `repTiers`.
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

    /// Séries comptées (hors échauffement, avec des répétitions), regroupées par exercice dans l'ordre de la séance.
    private static func groupedByExercise(_ sets: [WorkoutSet]) -> [(ExerciseReference, [WorkoutSet])] {
        var order: [ExerciseReference] = []
        var groups: [ExerciseReference: [WorkoutSet]] = [:]
        for set in sets.sorted(by: { $0.order < $1.order }) where set.setType != .warmup && (set.actualReps ?? 0) > 0 {
            if groups[set.exercise] == nil { order.append(set.exercise) }
            groups[set.exercise, default: []].append(set)
        }
        return order.map { ($0, groups[$0] ?? []) }
    }

    /// La charge sur laquelle une série compte : positive en charge externe, lest (ou zéro) sinon. Au centième de kilo : une
    /// charge en livres saisie au clavier (150 lb, 68,0389 kg) et la même proposée par le moteur (68,04 kg) sont une seule
    /// charge, pas deux lignes de répétitions ni un record d'un gramme (issue #196). Deux charges faisables distinctes restent
    /// distinctes : un quart de livre vaut onze centièmes de kilo.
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

    /// Une ligne par charge déjà faite lors d'une séance précédente, quand les répétitions dépassent le meilleur d'alors.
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

    // MARK: - Records séance par séance

    /// Les critères qu'une séance bat sur un exercice déjà fait avant : charge max, 1RM estimé, paliers de répétitions (charge
    /// externe ; pas le palier 1 quand la charge max est battue à la même valeur), puis répétitions à une charge déjà faite.
    /// Chaque critère garde la meilleure valeur de la séance et le meilleur résultat d'avant la séance, même s'il a été battu
    /// plusieurs fois dans la séance. Égaler n'est pas battre. `found` : les records de la séance, déjà calculés.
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
                // « À 1 rep » répète la charge max battue à la même valeur : une seule ligne suffit.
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

    /// Par palier, la série la plus lourde à au moins ce nombre de répétitions ; à égalité, la première.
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

/// Un critère de record, dans l'ordre où il s'affiche : le premier battu dans une séance est son critère principal.
public enum RecordCriterion: Sendable, Hashable {
    case maxWeight
    case estimatedOneRepMax
    /// La meilleure charge à au moins N répétitions (`RecordBook.repTiers`).
    case weightAtReps(Int)
    /// Le plus de répétitions à une charge (un lest ou une assistance hors charge externe ; 0 au poids du corps).
    case repsAtWeight(Double)
}

/// Un critère battu dans une séance : la meilleure valeur de la séance (kilos, ou répétitions pour `repsAtWeight`) et le
/// meilleur résultat d'avant la séance, `nil` quand il n'y en avait pas (« 🏆 nouveau »).
public struct BeatenCriterion: Sendable, Equatable {
    public var criterion: RecordCriterion
    public var value: Double
    public var previous: Double?
    /// La série qui donne la valeur : sa charge et ses répétitions.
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

    /// L'écart avec le meilleur résultat d'avant la séance ; `nil` sans résultat d'avant.
    public var gain: Double? { previous.map { value - $0 } }
}

/// Les critères battus par une séance sur un exercice, le principal en premier.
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
