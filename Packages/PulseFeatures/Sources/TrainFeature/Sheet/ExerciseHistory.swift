import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// A point of the progression curve: the best estimated 1RM of a session.
public struct ChartPoint: Identifiable, Equatable, Sendable {
    public var date: Date
    public var value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }

    public var id: Date { date }
}

/// A session of an exercise, summarized for the « Dernières séances » list.
public struct ExerciseHistoryLine: Identifiable, Equatable, Sendable {
    /// The session identifier.
    public var id: UUID
    public var date: Date
    /// The sets excluding warm-up: « 70 × 5 · 5 », « 60 × 8 · 70 × 5 · 5 », « 45 s · 40 s ».
    public var setsText: String
    /// The same sets spoken in words: « 70 kilos, 2 séries de 5 répétitions ». Equals `setsText` when nothing else is given.
    public var spokenSetsText: String
    public var maxRPE: Double?
    public var tonnageKg: Double
    public var hasRecord: Bool
    /// The session's best estimated one-rep max (Brzycki); `nil` without an external load (bodyweight, assisted, timed).
    public var oneRepMaxKg: Double?

    public init(id: UUID, date: Date, setsText: String, spokenSetsText: String? = nil, maxRPE: Double?, tonnageKg: Double,
                hasRecord: Bool, oneRepMaxKg: Double? = nil) {
        self.id = id
        self.date = date
        self.setsText = setsText
        self.spokenSetsText = spokenSetsText ?? setsText
        self.maxRPE = maxRPE
        self.tonnageKg = tonnageKg
        self.hasRecord = hasRecord
        self.oneRepMaxKg = oneRepMaxKg
    }
}

/// A set kept as the best: its load, its reps and the date of its session.
public struct BestSet: Equatable, Sendable {
    /// The entered load; for an assisted exercise, the assistance.
    public var weightKg: Double
    public var reps: Int
    public var date: Date
    public var isAssisted: Bool
    /// True for a bodyweight exercise, whose load is added weight.
    public var isBodyweight: Bool

    public init(weightKg: Double, reps: Int, date: Date, isAssisted: Bool = false, isBodyweight: Bool = false) {
        self.weightKg = weightKg
        self.reps = reps
        self.date = date
        self.isAssisted = isAssisted
        self.isBodyweight = isBodyweight
    }

    /// « 72,5 × 5 », « −15 × 8 » for an assistance; « 12 répétitions » without a load.
    public var text: String {
        guard weightKg > 0 else { return PulseSpoken.repetitions(reps) }
        return "\(ExerciseHistory.weightText(weightKg, isAssisted: isAssisted)) × \(reps)"
    }

    /// « 72,5 kilos, 5 répétitions », « assistance de 15 kilos, 8 répétitions », « 12 répétitions »: `text` spoken in words.
    public var spokenText: String {
        TrainText.spokenBestSet(self)
    }
}

/// What the session history says about an exercise: curve, best set, last sessions. Pure computation.
struct ExerciseHistory {
    /// A finished or abandoned session with the exercise's sets actually done (excluding warm-up).
    private struct Performance {
        var session: WorkoutSession
        var sets: [WorkoutSet]
    }

    private let performances: [Performance]
    private let loadKind: LoadKind

    /// The sessions of `sessions` where `exercise` was done, from most recent to oldest. The estimated 1RM only applies to an
    /// external load, as for records.
    init(sessions: [WorkoutSession], exercise: ExerciseReference, loadKind: LoadKind) {
        self.loadKind = loadKind
        performances = sessions
            .filter { $0.status == .completed || $0.status == .abandoned }
            .compactMap { session -> Performance? in
                let sets = session.sets
                    .filter { $0.exercise == exercise && $0.setType != .warmup && Self.isPerformed($0) }
                    .sorted { $0.order < $1.order }
                return sets.isEmpty ? nil : Performance(session: session, sets: sets)
            }
            .sorted { $0.session.startedAt > $1.session.startedAt }
    }

    /// The best estimated 1RM of each session since `start`, from oldest to most recent.
    func chart(since start: Date) -> [ChartPoint] {
        performances
            .filter { $0.session.startedAt >= start }
            .compactMap { performance in
                bestEstimate(in: performance.sets).map { ChartPoint(date: performance.session.startedAt, value: $0) }
            }
            .reversed()
    }

    /// The best estimated 1RM of the sessions started before `date`.
    func bestEstimate(before date: Date) -> Double? {
        performances.filter { $0.session.startedAt < date }.compactMap { bestEstimate(in: $0.sets) }.max()
    }

    /// The set with the highest estimated 1RM, then the heaviest load, then the most reps; the most recent on a tie.
    /// For an assisted exercise, the least assisted, then the most reps.
    var bestSet: BestSet? {
        let isAssisted = loadKind == .assisted
        var best: (set: BestSet, key: [Double])?
        for performance in performances.reversed() {
            for set in performance.sets {
                guard let reps = set.actualReps, reps > 0 else { continue }
                let weight = set.actualWeightKg ?? 0
                let key = isAssisted ? [-weight, Double(reps)] : [estimate(weight: weight, reps: reps) ?? 0, weight, Double(reps)]
                if best == nil || !key.lexicographicallyPrecedes(best?.key ?? []) {
                    best = (BestSet(weightKg: weight, reps: reps, date: performance.session.startedAt, isAssisted: isAssisted,
                                    isBodyweight: loadKind == .bodyweight), key)
                }
            }
        }
        return best?.set
    }

    /// The last `limit` sessions. Without `showsRPE` (RPE turned off on the detail screen, Overload `SPEC.md` §7.8), none shows
    /// an RPE: they stay saved and come back when it is turned on again.
    func lines(limit: Int, showsRPE: Bool = true) -> [ExerciseHistoryLine] {
        let loadKind = self.loadKind
        return performances.prefix(limit).map { performance in
            ExerciseHistoryLine(
                id: performance.session.id, date: performance.session.startedAt,
                setsText: Self.setsText(performance.sets, isAssisted: loadKind == .assisted),
                spokenSetsText: TrainText.spokenSets(performance.sets, loadKind: loadKind),
                maxRPE: showsRPE ? performance.sets.compactMap(\.rpe).max() : nil,
                tonnageKg: SessionTonnage.kilograms(of: performance.sets) { _ in loadKind },
                hasRecord: performance.sets.contains(where: \.isPersonalRecord),
                oneRepMaxKg: bestEstimate(in: performance.sets))
        }
    }

    /// « 72,5 », or « −15 » for an assistance, in the displayed unit.
    static func weightText(_ weight: Double, isAssisted: Bool, units: PulseUnits = .current) -> String {
        (isAssisted ? "\u{2212}" : "") + units.weightNumber(weight, maxFractionDigits: 2)
    }

    // MARK: - Internal

    private static func isPerformed(_ set: WorkoutSet) -> Bool {
        (set.actualReps ?? 0) > 0 || (set.durationSeconds ?? 0) > 0
    }

    private func estimate(weight: Double, reps: Int) -> Double? {
        loadKind == .external ? OneRepMax.brzycki(weightKg: weight, reps: reps) : nil
    }

    private func bestEstimate(in sets: [WorkoutSet]) -> Double? {
        sets.compactMap { set in set.actualReps.flatMap { estimate(weight: set.actualWeightKg ?? 0, reps: $0) } }.max()
    }

    /// Sets with the same load follow each other behind a single load: « 70 × 5 · 5 », « −25 × 8 » for an assistance. A set
    /// without a load shows only its reps, a timed set only its duration.
    private static func setsText(_ sets: [WorkoutSet], isAssisted: Bool) -> String {
        var groups: [(weight: Double, tokens: [String])] = []
        for set in sets {
            let weight = set.actualWeightKg ?? 0
            // A cardio set keeps its distance in parentheses: « 20 min (3,2 km) ».
            let distance = set.distanceMeters.map { " (" + SetDistanceText.written(meters: $0) + ")" } ?? ""
            let token = set.actualReps.map(String.init) ?? PulseFormat.restDuration(seconds: set.durationSeconds ?? 0) + distance
            if let last = groups.last, last.weight == weight {
                groups[groups.count - 1].tokens.append(token)
            } else {
                groups.append((weight, [token]))
            }
        }
        return groups.map { group in
            let tokens = group.tokens.joined(separator: " · ")
            guard group.weight > 0 else { return tokens }
            return "\(weightText(group.weight, isAssisted: isAssisted)) × \(tokens)"
        }.joined(separator: " · ")
    }
}
