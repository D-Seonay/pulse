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

    public init(totalSeconds: Double, runSeconds: Double, stationSeconds: Double, rows: [MixedRecapRow],
                totalDeltaSeconds: Double? = nil) {
        self.totalSeconds = totalSeconds
        self.runSeconds = runSeconds
        self.stationSeconds = stationSeconds
        self.rows = rows
        self.totalDeltaSeconds = totalDeltaSeconds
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
                          rows: rows, totalDeltaSeconds: isSameSteps ? deltas.reduce(0, +) : nil)
    }

    /// The sets of `session` that fall in the sequence, by order.
    private static func steps(of session: WorkoutSession?, in sequence: [MixedStepPosition]) -> [WorkoutSet] {
        (session?.sets ?? []).filter { sequence.indices.contains($0.order) }.sorted { $0.order < $1.order }
    }
}
