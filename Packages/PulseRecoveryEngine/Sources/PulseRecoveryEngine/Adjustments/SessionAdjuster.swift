import PulseDomain

/// Applies the recovery category table to a program day (spec V1 §6.5, spec M3 §9.3).
/// Exercises keep their order and identity: only `sets`, `targetRPE` and `restSeconds` change.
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
        // A mixed day runs on its own stopwatch: its `exercises` are only a fallback, so nothing is fine-tuned there. Only the
        // red-day advice (a session replaced by mobility or rest) applies.
        if day.isMixed, category != .overreached { return AdjustedSession(day: day) }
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
        case .moderateFatigue where day.runType == .long:
            return shorterLongRun(day) ?? AdjustedSession(day: day)
        case .overreached:
            let reason = String(localized: "Repos conseillé plutôt que la course", bundle: .module)
            return AdjustedSession(day: day, adjustments: [SessionAdjustment(kind: .suggestRest, reason: reason)])
        default:
            return AdjustedSession(day: day)
        }
    }

    /// The swap for an easy run. Guided intervals have no duration target: the easy run takes their estimated duration (warm-up,
    /// efforts, recoveries and cool-down, a distance effort counted at 6 min/km), in the reason and in `value` (minutes). Unguided
    /// intervals keep their target: the easy run has the same duration.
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

    /// Guided intervals of at least two reps lose 20% of them, rounded, and at least one: 8 → 6, 6 → 5, 2 → 1. The rest of the
    /// intervals does not change. `nil` without guided intervals or with a single rep: the day is then swapped instead.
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

    /// A long run never goes below these floors (min, km): below them, it is no longer a long run.
    public static let longRunFloorMinutes = 30
    public static let longRunFloorKm = 5.0

    /// A long run loses 20% of its target: minutes rounded to 5, kilometers to 0.5, never below the floors (60 → 50 min,
    /// 15 → 12 km, 35 → 30 min). Both targets, if there are two, shorten together. `value`: the target minutes, or the kilometers
    /// if there are none. `nil` without a target, or if the target is already at the floor.
    private static func shorterLongRun(_ day: RoutineDay) -> AdjustedSession? {
        var adjusted = day
        var details: [String] = []
        var value: Double?
        if let before = day.runTargetMinutes {
            let after = max(longRunFloorMinutes, Int((Double(before) * (1 - volumeReduction) / 5).rounded()) * 5)
            if after < before {
                adjusted.runTargetMinutes = after
                details.append(String(localized: "\(after) min au lieu de \(before)", bundle: .module))
                value = Double(after)
            }
        }
        if let before = day.runTargetKm {
            let after = max(longRunFloorKm, (before * (1 - volumeReduction) * 2).rounded() / 2)
            if after < before {
                adjusted.runTargetKm = after
                let units = PulseUnits.current
                let distance = units.distance(kilometres: after, maxFractionDigits: 1)
                let previous = units.distance(kilometres: before, maxFractionDigits: 1)
                details.append(String(localized: "\(distance) au lieu de \(previous)", bundle: .module))
                value = value ?? after
            }
        }
        guard !details.isEmpty else { return nil }
        let changes = details.joined(separator: ", ")
        let reason = String(localized: "Sortie longue raccourcie : \(changes)", bundle: .module)
        return AdjustedSession(day: adjusted, adjustments: [SessionAdjustment(kind: .shorterRun, reason: reason, value: value)])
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
