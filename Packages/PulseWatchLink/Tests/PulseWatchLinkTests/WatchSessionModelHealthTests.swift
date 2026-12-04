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

/// Les suppressions demandées par l'iPhone (spec V2c §12 a) : gardées tant que HealthKit ne les a pas faites (montre verrouillée),
/// retentées au lancement et quand l'app revient au premier plan.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WatchPendingDeletionTests {
    @Test func failedDeletionIsKeptAndRetriedAtLaunch() async {
        let deletions = InMemoryWatchDeletionStore()
        let workout = StubWatchWorkout()
        await workout.setDeleteFails(true)
        let bench = await Bench(workout: workout, deletions: deletions)
        let workoutID = UUID()
        await bench.model.receive(.message(.deleteWorkout(workoutID)))
        #expect(await workout.deletedWorkouts.isEmpty)
        #expect(deletions.all() == [workoutID])

        // Montre déverrouillée, app relancée : la suppression est refaite, puis oubliée.
        await workout.setDeleteFails(false)
        _ = await Bench(workout: workout, deletions: deletions)
        #expect(await workout.deletedWorkouts == [workoutID])
        #expect(deletions.all().isEmpty)
    }

    @Test func pendingDeletionsAreRetriedOnDemand() async {
        let deletions = InMemoryWatchDeletionStore()
        let workout = StubWatchWorkout()
        await workout.setDeleteFails(true)
        let bench = await Bench(workout: workout, deletions: deletions)
        let first = UUID()
        let second = UUID()
        await bench.model.receive(.message(.deleteWorkout(first)))
        await bench.model.receive(.message(.deleteWorkout(second)))
        #expect(deletions.all() == [first, second])
        await workout.setDeleteFails(false)
        await bench.model.deletePendingWorkouts()
        #expect(await workout.deletedWorkouts == [first, second])
        #expect(deletions.all().isEmpty)
        // La même demande relivrée ne s'ajoute pas deux fois.
        await workout.setDeleteFails(true)
        await bench.model.receive(.message(.deleteWorkout(first)))
        await bench.model.receive(.message(.deleteWorkout(first)))
        #expect(deletions.all() == [first])
    }

    @Test func userDefaultsStoreKeepsDeletionsAcrossLaunches() throws {
        let suite = "pulse.watch.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let first = UUID()
        let second = UUID()
        let store = UserDefaultsWatchDeletionStore(suiteName: suite)
        store.add(first)
        store.add(second)
        store.add(first)
        #expect(UserDefaultsWatchDeletionStore(suiteName: suite).all() == [first, second])
        store.remove(first)
        #expect(UserDefaultsWatchDeletionStore(suiteName: suite).all() == [second])
    }
}
