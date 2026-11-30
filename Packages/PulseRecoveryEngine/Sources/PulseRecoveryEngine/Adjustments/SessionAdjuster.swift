import PulseDomain

/// Applique le tableau de la catégorie de récupération à un jour du programme (spec V1 §6.5, spec M3 §9.3).
/// Les exercices gardent leur ordre et leur identité : seuls `sets`, `targetRPE` et `restSeconds` changent.
public enum SessionAdjuster {
    public static let normalExtraRestSeconds = 15
    public static let fatigueExtraRestSeconds = 45
    public static let fatigueRPECap = 7.5
    public static let volumeReduction = 0.2
    public static let mobilityMinutes = 20

    public static func adjust(_ day: RoutineDay, category: RecoveryCategory) -> AdjustedSession {
        switch day.kind {
        case .strength: adjustStrength(day, category: category)
        case .run: adjustRun(day, category: category)
        }
    }

    private static func adjustStrength(_ day: RoutineDay, category: RecoveryCategory) -> AdjustedSession {
        switch category {
        case .optimal:
            return AdjustedSession(day: day)
        case .normal:
            var adjusted = day
            adjusted.exercises = day.exercises.map { addingRest(normalExtraRestSeconds, to: $0) }
            return AdjustedSession(day: adjusted, adjustments: [restAdjustment(normalExtraRestSeconds)])
        case .moderateFatigue:
            return moderateFatigue(day)
        case .overreached:
            let reason = String(localized: "Séance remplacée par \(mobilityMinutes) min de mobilité ou du repos, au choix",
                                bundle: .module)
            return AdjustedSession(day: day,
                                   adjustments: [SessionAdjustment(kind: .replaceWithMobility, reason: reason,
                                                                   value: Double(mobilityMinutes))])
        }
    }

    private static func moderateFatigue(_ day: RoutineDay) -> AdjustedSession {
        var adjustments: [SessionAdjustment] = []
        let before = day.exercises.reduce(0) { $0 + $1.sets }
        let reduced = VolumeReducer.reduce(day.exercises, by: volumeReduction)
        if reduced.removedSets > 0 {
            let after = before - reduced.removedSets
            let reason = String(localized: "Volume réduit de \(before) à \(after) séries", bundle: .module)
            adjustments.append(SessionAdjustment(kind: .volume, reason: reason, value: Double(-reduced.removedSets)))
        }
        var exercises = reduced.exercises
        if exercises.contains(where: { $0.targetRPE > fatigueRPECap }) {
            for index in exercises.indices { exercises[index].targetRPE = min(exercises[index].targetRPE, fatigueRPECap) }
            adjustments.append(SessionAdjustment(kind: .rpeCap, reason: String(localized: "Effort plafonné à RPE 7,5", bundle: .module),
                                                 value: fatigueRPECap))
        }
        exercises = exercises.map { addingRest(fatigueExtraRestSeconds, to: $0) }
        adjustments.append(restAdjustment(fatigueExtraRestSeconds))
        var adjusted = day
        adjusted.exercises = exercises
        return AdjustedSession(day: adjusted, adjustments: adjustments, removedSets: reduced.removedSets)
    }

    private static func adjustRun(_ day: RoutineDay, category: RecoveryCategory) -> AdjustedSession {
        switch category {
        case .moderateFatigue where day.runType == .intervals:
            if let lighter = lighterIntervals(day) { return lighter }
            return AdjustedSession(day: day, adjustments: [easyRunInstead(of: day)])
        case .overreached:
            let reason = String(localized: "Repos conseillé plutôt que la course", bundle: .module)
            return AdjustedSession(day: day, adjustments: [SessionAdjustment(kind: .suggestRest, reason: reason)])
        default:
            return AdjustedSession(day: day)
        }
    }

    /// L'échange contre une sortie facile. Un fractionné guidé n'a pas d'objectif de durée : la sortie facile prend sa durée
    /// estimée (échauffement, efforts, récupérations et retour au calme, un effort en distance compté à 6 min/km), dans la raison
    /// et dans `value` (minutes). Un fractionné non guidé garde son objectif : la sortie facile a la même durée.
    private static func easyRunInstead(of day: RoutineDay) -> SessionAdjustment {
        guard let intervals = day.runIntervals else {
            return SessionAdjustment(kind: .swapIntervalsForEasy,
                                     reason: String(localized: "Fractionné remplacé par une sortie facile", bundle: .module))
        }
        let minutes = intervals.estimatedMinutes()
        return SessionAdjustment(kind: .swapIntervalsForEasy,
                                 reason: String(localized: "Fractionné remplacé par une sortie facile de \(minutes) min", bundle: .module),
                                 value: Double(minutes))
    }

    /// Un fractionné guidé d'au moins deux répétitions en perd 20 %, arrondi, et au moins une : 8 → 6, 6 → 5, 2 → 1. Le reste
    /// du fractionné ne change pas. `nil` sans fractionné guidé ou avec une seule répétition : il est alors échangé.
    private static func lighterIntervals(_ day: RoutineDay) -> AdjustedSession? {
        guard var intervals = day.runIntervals?.clamped, intervals.repetitions >= 2 else { return nil }
        let before = intervals.repetitions
        let removed = max(1, Int((Double(before) * volumeReduction).rounded()))
        intervals.repetitions = before - removed
        var adjusted = day
        adjusted.runIntervals = intervals
        let reason = String(localized: "Fractionné allégé : \(intervals.repetitions) répétitions au lieu de \(before)", bundle: .module)
        return AdjustedSession(day: adjusted, adjustments: [SessionAdjustment(kind: .lighterIntervals, reason: reason,
                                                                             value: Double(-removed))])
    }

    private static func addingRest(_ seconds: Int, to exercise: RoutineExercise) -> RoutineExercise {
        var copy = exercise
        copy.restSeconds += seconds
        return copy
    }

    private static func restAdjustment(_ seconds: Int) -> SessionAdjustment {
        SessionAdjustment(kind: .rest, reason: String(localized: "Repos rallongés de \(seconds) secondes", bundle: .module),
                          value: Double(seconds))
    }
}
