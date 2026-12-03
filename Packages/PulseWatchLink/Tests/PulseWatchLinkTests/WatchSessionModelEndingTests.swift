import Foundation
@testable import PulseWatchLink
import Testing

/// Fin de la séance et oubli : séance HealthKit enregistrée ou jetée, compte rendu, écrans de fin (spec V2c §4.5 et §5.5).
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WatchSessionModelEndingTests {
    @Test func finishedSessionSavesTheWorkoutAndReportsIt() async {
        let workoutID = UUID()
        let bench = await Bench(workout: StubWatchWorkout(summary: (workoutID, 118, 162)))
        bench.clock.set(at(60))
        await bench.model.receive(message(makeState()))
        let endedAt = at(3600)
        bench.clock.set(endedAt.addingTimeInterval(10 * 60))

        await bench.model.receive(message(makeState(revision: 3700, ending: .finished(endedAt: endedAt))))

        #expect(await bench.workout.finishes.map(\.sessionID) == [sessionA])
        #expect(await bench.workout.finishes.map(\.endedAt) == [endedAt])
        #expect(await bench.workout.discards == 0)
        #expect(await bench.link.transfers == [WatchWorkoutReport(
            sessionID: sessionA, outcome: .saved(workoutID: workoutID), averageHeartRate: 118, maxHeartRate: 162
        )])
        #expect(bench.model.screen == .ended)

        await bench.clock.waitForSleeper(until: bench.clock.now.addingTimeInterval(3))
        bench.clock.advance(to: bench.clock.now.addingTimeInterval(3))
        await bench.until { $0.screen == .idle }
        #expect(bench.model.state == nil)
    }

    @Test func lateJoinDiscardsTheWorkout() async {
        let bench = await Bench()
        bench.clock.set(at(6 * 60))
        await bench.model.receive(message(makeState()))
        #expect(await bench.workout.begins == [at(6 * 60)])
        bench.clock.set(at(3610))

        await bench.model.receive(message(makeState(revision: 3700, ending: .finished(endedAt: at(3600)))))

        #expect(await bench.workout.finishes.isEmpty)
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers.map(\.outcome) == [.discarded])
    }

    @Test func endingReceivedTooLateDiscards() async {
        let bench = await Bench()
        bench.clock.set(at(60))
        await bench.model.receive(message(makeState()))
        bench.clock.set(at(3600 + 31 * 60))

        await bench.model.receive(message(makeState(revision: 3700, ending: .finished(endedAt: at(3600)))))

        #expect(await bench.workout.finishes.isEmpty)
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers.map(\.outcome) == [.discarded])
    }

    @Test func abandonedSessionDiscards() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState()))
        await bench.model.receive(message(makeState(revision: 600, ending: .abandoned)))
        #expect(await bench.workout.finishes.isEmpty)
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers.map(\.outcome) == [.discarded])
        #expect(bench.model.screen == .ended)
        #expect(!bench.model.canSendCommands)
    }

    @Test func duplicateEndingIsHandledOnce() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState()))
        let ended = makeState(revision: 600, ending: .abandoned)
        await bench.model.receive(message(ended))
        await bench.model.receive(message(ended))
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers.count == 1)
    }

    @Test func forgottenSessionDiscardsAfterThreeHours() async {
        let bench = await Bench()
        let threeHours: TimeInterval = 3 * 3600
        await bench.model.receive(message(makeState(revision: 10, lastAction: 0)))
        await bench.clock.waitForSleeper(until: at(threeHours))
        // Une action plus récente repousse l'oubli ; l'ancienne échéance disparaît.
        await bench.model.receive(message(makeState(revision: 600, lastAction: 600)))
        await bench.clock.waitForSleeper(until: at(600 + threeHours))
        #expect(!bench.clock.deadlines.contains(at(threeHours)))

        bench.clock.advance(to: at(threeHours))
        #expect(bench.model.state != nil)
        bench.clock.advance(to: at(600 + threeHours))
        await bench.until { $0.state == nil }

        #expect(bench.model.screen == .waitingOnPhone)
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers == [WatchWorkoutReport(sessionID: sessionA, outcome: .discarded, averageHeartRate: nil,
                                                                   maxHeartRate: nil)])
        #expect(bench.clock.deadlines.isEmpty)
        // L'écran reste jusqu'au prochain état, même après une relance de l'app.
        await bench.model.launched()
        #expect(bench.model.screen == .waitingOnPhone)
    }

    @Test func stateAfterForgetDoesNotRestartTheWorkout() async {
        let bench = await Bench()
        let threeHours: TimeInterval = 3 * 3600
        await bench.model.receive(message(makeState(revision: 10, lastAction: 0)))
        await bench.clock.waitForSleeper(until: at(threeHours))
        bench.clock.advance(to: at(threeHours))
        await bench.until { $0.screen == .waitingOnPhone }

        // Une action sur l'iPhone : la séance revient, sans nouvelle séance HealthKit (la sienne a été jetée).
        bench.clock.set(at(threeHours + 60))
        await bench.model.receive(message(makeState(revision: threeHours + 60, lastAction: threeHours + 60)))
        #expect(bench.model.screen == .set)
        #expect(bench.model.state?.sessionID == sessionA)
        #expect(await bench.workout.begins == [start])
        #expect(await bench.workout.status == .none)

        // Une autre séance, elle, commence la sienne.
        await bench.model.receive(message(makeState(sessionB, revision: threeHours + 120, lastAction: threeHours + 60)))
        #expect(await bench.workout.begins == [start, at(threeHours + 60)])
    }

    @Test func noSessionWhileWaitingOnPhoneGoesIdle() async {
        let bench = await Bench()
        // Reçu déjà oublié : la montre n'ouvre pas de séance HealthKit pour lui.
        bench.clock.set(at(3 * 3600 + 1))
        await bench.model.receive(message(makeState(revision: 10, lastAction: 0)))
        #expect(bench.model.screen == .waitingOnPhone)
        #expect(await bench.workout.begins.isEmpty)

        await bench.model.receive(message(nil))
        #expect(bench.model.screen == .idle)
    }

    // MARK: Courses entre fermetures

    @Test func noSessionRightAfterTheEndingKeepsTheSavedWorkout() async {
        let workoutID = UUID()
        let bench = await Bench(workout: StubWatchWorkout(summary: (workoutID, 118, 162)))
        await bench.model.receive(message(makeState()))
        bench.clock.set(at(3610))
        await bench.workout.hold(.finish)
        let ending = Task { await bench.model.receive(message(makeState(revision: 3700, ending: .finished(endedAt: at(3600))))) }
        await bench.workout.waitUntilSuspended(.finish)

        // L'iPhone publie « aucune séance » juste après l'état final : la fin garde la main.
        await bench.settle(Task { await bench.model.receive(message(nil)) })
        #expect(await bench.workout.discards == 0)
        #expect(await bench.link.transfers.isEmpty)

        await bench.workout.release(.finish)
        await bench.settle(ending)
        #expect(await bench.workout.finishes.map(\.sessionID) == [sessionA])
        #expect(await bench.workout.discards == 0)
        #expect(await bench.link.transfers.map(\.outcome) == [.saved(workoutID: workoutID)])
        #expect(bench.model.screen == .ended)
    }

    @Test func secondEndingWhileClosingIsHandledOnce() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState()))
        bench.clock.set(at(3610))
        await bench.workout.hold(.finish)
        let first = Task { await bench.model.receive(message(makeState(revision: 3700, ending: .finished(endedAt: at(3600))))) }
        await bench.workout.waitUntilSuspended(.finish)
        let second = Task { await bench.model.receive(message(makeState(revision: 3800, ending: .finished(endedAt: at(3600))))) }
        await bench.until { $0.state?.revision == at(3800) }

        await bench.workout.release(.finish)
        await bench.settle(first)
        await bench.settle(second)
        #expect(await bench.workout.finishes.count == 1)
        #expect(await bench.workout.discards == 0)
        #expect(await bench.link.transfers.count == 1)
    }

    @Test func endingWhileForgettingDoesNotCloseTwice() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(revision: 10, lastAction: 0)))
        await bench.workout.hold(.discard)
        await bench.clock.waitForSleeper(until: at(3 * 3600))
        bench.clock.advance(to: at(3 * 3600))
        await bench.workout.waitUntilSuspended(.discard)
        let ending = Task {
            await bench.model.receive(message(makeState(revision: 3 * 3600 + 10, ending: .finished(endedAt: at(3600)))))
        }
        await bench.until { $0.state?.ending != nil }

        await bench.workout.release(.discard)
        await bench.settle(ending)
        #expect(await bench.workout.discards == 1)
        #expect(await bench.workout.finishes.isEmpty)
        #expect(await bench.link.transfers.map(\.outcome) == [.discarded])
    }

    // MARK: Reprise après un plantage

    @Test func recoveredWorkoutOfThisSessionIsAdopted() async {
        let bench = await Bench(workout: StubWatchWorkout(recovered: .running(beganAt: at(30))))
        await bench.model.receive(message(makeState()))
        #expect(await bench.workout.begins.isEmpty)
        #expect(await bench.workout.discards == 0)

        bench.clock.set(at(3610))
        await bench.model.receive(message(makeState(revision: 3700, ending: .finished(endedAt: at(3600)))))
        #expect(await bench.workout.finishes.map(\.sessionID) == [sessionA])
    }

    @Test func recoveredWorkoutFromAnEarlierSessionIsNotAdopted() async {
        // La montre a planté pendant une séance précédente : sa séance HealthKit commencée une heure avant n'est pas celle-ci.
        let bench = await Bench(workout: StubWatchWorkout(recovered: .running(beganAt: at(-3600))))
        await bench.model.receive(message(makeState()))
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers.isEmpty)
        #expect(await bench.workout.begins == [start])
    }
}
