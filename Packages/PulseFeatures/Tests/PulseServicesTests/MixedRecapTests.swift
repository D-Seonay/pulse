import Foundation
import PulseDomain
import PulseServices
import Testing

/// The recap of a mixed day: splits by step, and the difference with the last session of the same day.
struct MixedRecapTests {
    /// 2 rounds × (1 km run, SkiErg 1000 m): four steps.
    private let circuit = MixedCircuit(rounds: 2, steps: [
        MixedStep(exerciseID: "running", target: .meters(1_000)),
        MixedStep(exerciseID: "skierg", target: .meters(1_000))
    ])

    /// A saved mixed session whose step `order` took `seconds[order]`; the sets are stored out of order.
    private func session(_ seconds: [Int], exercises: [String]? = nil) -> WorkoutSession {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let ids = exercises ?? circuit.sequence.map(\.step.exerciseID)
        let sets = zip(seconds.indices, seconds).map { order, duration in
            WorkoutSet(order: order, exercise: .content(id: ids[order]), exerciseName: ids[order], setType: .working,
                       durationSeconds: duration)
        }
        return WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed, title: "Course + SkiErg",
                              sets: sets.reversed(), createdAt: date, updatedAt: date)
    }

    @Test func deltasCompareByPosition() {
        let recap = MixedRecap.make(session: session([290, 255, 300, 262]), circuit: circuit,
                                    previous: session([300, 250, 310, 260]))
        #expect(recap.rows.map(\.position) == circuit.sequence)
        #expect(recap.rows.map(\.seconds) == [290, 255, 300, 262])
        #expect(recap.rows.map(\.deltaSeconds) == [-10, 5, -10, 2])
        #expect(recap.totalSeconds == 1_107 && recap.runSeconds == 590 && recap.stationSeconds == 517)
        #expect(recap.totalDeltaSeconds == -13)
    }

    @Test func firstSessionHasNoDeltas() {
        let recap = MixedRecap.make(session: session([290, 255, 300, 262]), circuit: circuit, previous: nil)
        #expect(recap.rows.map(\.seconds) == [290, 255, 300, 262])
        #expect(recap.rows.allSatisfy { $0.deltaSeconds == nil })
        #expect(recap.totalSeconds == 1_107 && recap.totalDeltaSeconds == nil)
    }

    @Test func stoppedPreviousSessionComparesOnlyCommonSteps() {
        let recap = MixedRecap.make(session: session([290, 255, 300, 262]), circuit: circuit, previous: session([300, 250]))
        #expect(recap.rows.map(\.deltaSeconds) == [-10, 5, nil, nil])
        // Totals over different steps would not compare.
        #expect(recap.totalDeltaSeconds == nil)

        let stopped = MixedRecap.make(session: session([290, 255]), circuit: circuit, previous: session([300, 250, 310, 260]))
        #expect(stopped.rows.map(\.deltaSeconds) == [-10, 5])
        #expect(stopped.totalSeconds == 545 && stopped.totalDeltaSeconds == nil)
    }

    @Test func aStepDoneWithAnotherExerciseIsNotCompared() {
        let previous = session([300, 250, 310, 260], exercises: ["running", "rowing", "running", "skierg"])
        let recap = MixedRecap.make(session: session([290, 255, 300, 262]), circuit: circuit, previous: previous)
        #expect(recap.rows.map(\.deltaSeconds) == [-10, nil, -10, 2])
        #expect(recap.totalDeltaSeconds == nil)
    }
}
