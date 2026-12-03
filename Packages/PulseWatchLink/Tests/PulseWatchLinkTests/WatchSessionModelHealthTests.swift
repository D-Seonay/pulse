import Foundation
@testable import PulseWatchLink
import Testing

/// Ce que l'iPhone apprend de la séance HealthKit de la montre (spec V2c §5.6), sans attendre un geste au poignet.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WatchSessionModelHealthTests {
    private func requests(_ bench: Bench) async -> [WatchWorkoutStatus] {
        await bench.link.sent.compactMap { if case let .requestState(status) = $0 { status } else { nil } }
    }

    /// Séries validées sur l'iPhone seulement : aucune commande ne part de la montre, et l'iPhone doit pourtant savoir qu'elle
    /// mesure la séance, sinon il écrit aussi l'entraînement.
    @Test func beganWorkoutIsReportedToThePhoneWithoutACommand() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState()))
        #expect(await bench.workout.begins == [start])
        #expect(await requests(bench) == [.none, .running(beganAt: start)])
        #expect(await bench.commands().isEmpty)
        // Un état suivant de la même séance ne recommence rien et ne redemande rien.
        await bench.model.receive(message(makeState(revision: 20)))
        #expect(await requests(bench).count == 2)
    }

    @Test func adoptedRecoveredWorkoutIsReportedToThePhone() async {
        let bench = await Bench(workout: StubWatchWorkout(recovered: .running(beganAt: at(30))))
        await bench.model.receive(message(makeState()))
        #expect(await bench.workout.begins.isEmpty)
        #expect(await requests(bench) == [.running(beganAt: at(30)), .running(beganAt: at(30))])
    }

    @Test func failedBeginIsNotReported() async {
        let bench = await Bench(workout: StubWatchWorkout(beginFails: true))
        await bench.model.receive(message(makeState()))
        #expect(await bench.workout.begins == [start])
        #expect(await requests(bench) == [.none])
    }
}

