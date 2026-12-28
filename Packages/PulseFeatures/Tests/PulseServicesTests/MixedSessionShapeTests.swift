import Foundation
import PulseDomain
import PulseServices
import Testing

/// Telling a session saved by the mixed flow from an ordinary strength session of the same routine day.
struct MixedSessionShapeTests {
    /// 2 rounds × (1 km run, SkiErg 1000 m, 100 wall balls): six steps.
    private let circuit = MixedCircuit(rounds: 2, steps: [
        MixedStep(exerciseID: "running", target: .meters(1_000)),
        MixedStep(exerciseID: "skierg", target: .meters(1_000)),
        MixedStep(exerciseID: "wall-balls", target: .reps(100), loadKg: 6)
    ])

    private func session(_ exercises: [String], durations: [Int?]? = nil, kind: SessionKind = .strength) -> WorkoutSession {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let sets = exercises.enumerated().map { order, id in
            WorkoutSet(order: order, exercise: .content(id: id), exerciseName: id, setType: .working,
                       actualReps: durations == nil ? 10 : nil,
                       durationSeconds: durations.map { $0[order] } ?? 200)
        }
        return WorkoutSession(startedAt: date, kind: kind, source: .pulse, status: .completed, title: "Course + stations",
                              sets: sets.reversed(), createdAt: date, updatedAt: date)
    }

    @Test func aSessionOfTheMixedFlowMatchesItsCircuit() {
        #expect(MixedSessionShape.matches(session(circuit.sequence.map(\.step.exerciseID)), circuit: circuit))
        // A stopped session: only the first steps.
        #expect(MixedSessionShape.matches(session(["running", "skierg"]), circuit: circuit))
    }

    @Test func aStrengthSessionOfTheFallbackStationsDoesNotMatch() {
        // « Saisir une séance passée » or an older app version: one set per distinct station, from order 0.
        #expect(!MixedSessionShape.matches(session(["skierg", "wall-balls"]), circuit: circuit))
        #expect(!MixedSessionShape.matches(session([]), circuit: circuit))
        // More sets than the circuit has steps.
        let tooLong = circuit.sequence.map(\.step.exerciseID) + ["running"]
        #expect(!MixedSessionShape.matches(session(tooLong), circuit: circuit))
        #expect(!MixedSessionShape.matches(session(["running", "skierg"], kind: .run), circuit: circuit))
    }

    @Test func withoutItsCircuitASessionLooksMixedOnlyWithTimedSetsAndARun() {
        #expect(MixedSessionShape.looksMixed(session(["running", "skierg"], durations: [270, 240])))
        #expect(!MixedSessionShape.looksMixed(session(["skierg", "wall-balls"], durations: [240, 180])))
        #expect(!MixedSessionShape.looksMixed(session(["running", "skierg"], durations: [270, nil])))
        #expect(!MixedSessionShape.looksMixed(session([])))
        #expect(!MixedSessionShape.looksMixed(session(["running"], durations: [270], kind: .run)))
    }
}
