import Foundation
import PulseDomain

/// One completed step of a saved mixed session and its difference with the same step of the previous session.
public struct MixedRecapRow: Sendable, Equatable {
    public var position: MixedStepPosition
    public var seconds: Double
    /// Negative when faster; `nil` without the same step in the previous session.
    public var deltaSeconds: Double?

    public init(position: MixedStepPosition, seconds: Double, deltaSeconds: Double? = nil) {
        self.position = position
        self.seconds = seconds
        self.deltaSeconds = deltaSeconds
    }
}

/// The recap of a saved mixed session: total, run and station times, and each step compared with the previous session of
/// the same day.
public struct MixedRecap: Sendable, Equatable {
    public var totalSeconds: Double
    public var runSeconds: Double
    public var stationSeconds: Double
    public var rows: [MixedRecapRow]
    /// The difference of the totals, only when both sessions did exactly the same steps; `nil` otherwise.
    public var totalDeltaSeconds: Double?
    /// The number of steps of the circuit; `nil` for a recap rebuilt without its circuit.
    public var plannedSteps: Int?

    public init(totalSeconds: Double, runSeconds: Double, stationSeconds: Double, rows: [MixedRecapRow],
                totalDeltaSeconds: Double? = nil, plannedSteps: Int? = nil) {
        self.totalSeconds = totalSeconds
        self.runSeconds = runSeconds
        self.stationSeconds = stationSeconds
        self.rows = rows
        self.totalDeltaSeconds = totalDeltaSeconds
        self.plannedSteps = plannedSteps
    }

    /// True when fewer steps than the circuit's were done (« Arrêter »); `nil` without the circuit.
    public var isStopped: Bool? {
        plannedSteps.map { rows.count < $0 }
    }

    /// One row per set of `session`, placed in `circuit` by its `order` (sequence index); a set outside the circuit is left
    /// out. A row is compared with the set of the same order in `previous`, if it was done with the same exercise.
    public static func make(session: WorkoutSession, circuit: MixedCircuit, previous: WorkoutSession?) -> MixedRecap {
        let sequence = circuit.sequence
        let references = Dictionary(steps(of: previous, in: sequence).map { ($0.order, $0) }) { first, _ in first }
        let rows = steps(of: session, in: sequence).map { set in
            let seconds = Double(set.durationSeconds ?? 0)
            let reference = references[set.order].flatMap { $0.exercise == set.exercise ? $0.durationSeconds : nil }
            return MixedRecapRow(position: sequence[set.order], seconds: seconds,
                                 deltaSeconds: reference.map { seconds - Double($0) })
        }
        let runSeconds = rows.filter(\.position.step.isRun).reduce(0) { $0 + $1.seconds }
        let stationSeconds = rows.filter { !$0.position.step.isRun }.reduce(0) { $0 + $1.seconds }
        let deltas = rows.compactMap(\.deltaSeconds)
        let isSameSteps = !rows.isEmpty && deltas.count == rows.count && references.count == rows.count
        return MixedRecap(totalSeconds: runSeconds + stationSeconds, runSeconds: runSeconds, stationSeconds: stationSeconds,
                          rows: rows, totalDeltaSeconds: isSameSteps ? deltas.reduce(0, +) : nil, plannedSteps: sequence.count)
    }

    /// The recap of `session` without its circuit (a recap reopened after a relaunch): each set is one step of a single round,
    /// rebuilt from its exercise, distance, reps or duration and load. The totals are compared only when both sessions saved
    /// the same number of steps.
    public static func make(session: WorkoutSession, previous: WorkoutSession?) -> MixedRecap {
        let steps = session.sets.sorted { $0.order < $1.order }.map { set in
            var target = MixedTarget.seconds(set.durationSeconds ?? 0)
            if let reps = set.actualReps { target = .reps(reps) }
            if let meters = set.distanceMeters { target = .meters(meters) }
            return MixedStep(exerciseID: set.exercise.contentID ?? set.exerciseName, target: target, loadKg: set.actualWeightKg)
        }
        var recap = make(session: session, circuit: MixedCircuit(rounds: 1, steps: steps), previous: previous)
        if previous?.sets.count != session.sets.count { recap.totalDeltaSeconds = nil }
        recap.plannedSteps = nil
        return recap
    }

    /// The sets of `session` that fall in the sequence, by order.
    private static func steps(of session: WorkoutSession?, in sequence: [MixedStepPosition]) -> [WorkoutSet] {
        (session?.sets ?? []).filter { sequence.indices.contains($0.order) }.sorted { $0.order < $1.order }
    }
}

/// A saved mixed session's recap with what the recap screen shows about the session.
public struct MixedSessionRecap: Sendable, Equatable {
    public var sessionID: UUID
    public var title: String
    public var startedAt: Date
    public var recap: MixedRecap

    public init(session: WorkoutSession, recap: MixedRecap) {
        sessionID = session.id
        title = session.title
        startedAt = session.startedAt
        self.recap = recap
    }
}
