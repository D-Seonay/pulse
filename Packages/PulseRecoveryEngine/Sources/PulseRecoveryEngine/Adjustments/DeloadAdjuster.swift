import PulseDomain

/// The deload week (spec M6 §10): 40% fewer sets on each strength session, loads 10% lower. Exercises keep their order and
/// identity; supersets lose their sets together.
public enum DeloadAdjuster {
    public static let volumeReduction = 0.4
    /// The factor applied to the loads suggested during the deload.
    public static let loadFactor = 0.9

    /// The named adjustment carried by a session started during a deload, applied or declined.
    public static var adjustment: SessionAdjustment {
        SessionAdjustment(kind: .deload, reason: String(localized: "Semaine de décharge : volume −40 %, charges −10 %", bundle: .module),
                          value: volumeReduction)
    }

    /// The named adjustment of a session started during the planned deload week of a block (#247): the same deload, planned.
    public static var plannedAdjustment: SessionAdjustment {
        SessionAdjustment(kind: .deload,
                          reason: String(localized: "Décharge prévue du bloc : volume −40 %, charges −10 %", bundle: .module),
                          value: volumeReduction)
    }

    /// Removes 40% of the sets of a strength day; a run day, or a mixed day (its own stopwatch flow), stays as it is.
    public static func apply(_ day: RoutineDay) -> AdjustedSession {
        guard day.kind == .strength, !day.isMixed else { return AdjustedSession(day: day) }
        let reduced = VolumeReducer.reduce(day.exercises, by: volumeReduction)
        var adjusted = day
        adjusted.exercises = reduced.exercises
        return AdjustedSession(day: adjusted, adjustments: [adjustment], removedSets: reduced.removedSets)
    }
}
