import PulseDomain

/// The instruction for a block week (#247), on top of the session-by-session progression. Accumulation adds nothing; the planned
/// deload is the one from `DeloadAdjuster`. What remains is intensification: the target RPE of each exercise goes up by 0.5,
/// without exceeding 9; sets, reps and rests do not change.
public enum BlockAdjuster {
    public static let intensificationRPEIncrease = 0.5
    /// The ceiling of the raised RPE: a target RPE already above it does not go down.
    public static let intensificationRPECeiling = 9.0

    /// The named adjustment carried by a session of the intensification week.
    public static var intensificationAdjustment: SessionAdjustment {
        SessionAdjustment(kind: .blockIntensification,
                          reason: String(localized: "Semaine d'intensification : RPE visé + 0,5", bundle: .module),
                          value: intensificationRPEIncrease)
    }

    /// Raises the target RPE of a strength day; a run day, a mixed day, or a day where no RPE can go up, stays as it is, with no
    /// adjustment.
    public static func intensify(_ day: RoutineDay) -> AdjustedSession {
        guard day.kind == .strength, !day.isMixed else { return AdjustedSession(day: day) }
        var adjusted = day
        adjusted.exercises = day.exercises.map { exercise in
            var copy = exercise
            copy.targetRPE = intensified(exercise.targetRPE)
            return copy
        }
        guard adjusted.exercises != day.exercises else { return AdjustedSession(day: day) }
        return AdjustedSession(day: adjusted, adjustments: [intensificationAdjustment])
    }

    /// RPE + 0.5, capped at 9; an RPE already at 9 or more stays the same.
    static func intensified(_ rpe: Double) -> Double {
        rpe >= intensificationRPECeiling ? rpe : min(rpe + intensificationRPEIncrease, intensificationRPECeiling)
    }
}
