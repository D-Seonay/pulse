import Foundation
import PulseDomain

/// Tells a session saved by the mixed flow from an ordinary strength session of the same routine day: one logged with
/// « Saisir une séance passée », or started on an older app version from the day's fallback stations. Only a session the
/// mixed flow saved gets a mixed recap or serves as the reference of the next mixed session.
public enum MixedSessionShape {
    /// True when `session` is a strength session with at least one set and every set is the step of `circuit` at its order,
    /// done with that step's exercise: the mixed flow saves one set per completed step, in sequence order.
    public static func matches(_ session: WorkoutSession, circuit: MixedCircuit) -> Bool {
        let sequence = circuit.sequence
        guard session.kind == .strength, !session.sets.isEmpty else { return false }
        return session.sets.allSatisfy { set in
            sequence.indices.contains(set.order) && set.exercise == .content(id: sequence[set.order].step.exerciseID)
        }
    }

    /// The rule when the circuit is gone (the routine day or its program was deleted): the mixed flow saves a timed set per
    /// step and every circuit has a run step, so the session is a strength session whose sets all have a duration and at
    /// least one of which is the run exercise. A stopped session that never reached a run step is read as ordinary.
    public static func looksMixed(_ session: WorkoutSession) -> Bool {
        guard session.kind == .strength, !session.sets.isEmpty else { return false }
        return session.sets.allSatisfy { $0.durationSeconds != nil }
            && session.sets.contains { $0.exercise == .content(id: MixedCircuit.runExerciseID) }
    }
}
