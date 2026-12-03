import Foundation
@testable import PulseWatchLink
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WatchSessionModelTests {
    // MARK: États reçus

    @Test func olderRevisionIsIgnored() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(revision: 10, title: "Récente")))
        await bench.model.receive(message(makeState(revision: 5, title: "Ancienne")))
        #expect(bench.model.state?.title == "Récente")
        #expect(bench.model.state?.revision == at(10))
    }

    @Test func otherSessionReplacesTheState() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(sessionA, revision: 10)))
        await bench.model.receive(message(makeState(sessionB, revision: 5, title: "Pull")))
        #expect(bench.model.state?.sessionID == sessionB)
        #expect(bench.model.state?.title == "Pull")
        // La séance HealthKit de l'ancienne séance est jetée, une nouvelle commence.
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers == [WatchWorkoutReport(sessionID: sessionA, outcome: .discarded, averageHeartRate: nil,
                                                                   maxHeartRate: nil)])
        #expect(await bench.workout.begins.count == 2)
    }

    @Test func editedValuesClearOnlyWhenTheShownSetChanges() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(revision: 10)))
        bench.model.focusedField = .reps
        await bench.model.crown(steps: 2)
        await bench.model.receive(message(makeState(revision: 11)))
        #expect(bench.model.editedReps == 7)
        await bench.model.receive(message(makeState(revision: 12, current: makeSet(setTwo, number: 2))))
        #expect(bench.model.editedReps == nil)
        #expect(bench.model.focusedField == nil)
    }

    @Test func unsupportedVersionAsksToUpdate() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState()))
        await bench.model.receive(.unsupportedVersion(2))
        #expect(bench.model.lastError == WatchSessionText.updateBothApps)
        #expect(bench.model.state?.sessionID == sessionA)
    }

    @Test func deleteWorkoutMessageDeletesOnTheWatch() async {
        let bench = await Bench()
        let workoutID = UUID()
        await bench.model.receive(.message(.deleteWorkout(workoutID)))
        #expect(await bench.workout.deletedWorkouts == [workoutID])
    }

    // MARK: Repos

    @Test func restEndVibratesAndAnnouncesAtEndsAt() async {
        let bench = await Bench()
        let rest = makeRest(endsIn: 90)
        await bench.model.receive(message(makeState(rest: rest)))
        #expect(bench.model.screen == .rest)
        await bench.clock.waitForSleeper(until: at(90))
        #expect(await bench.haptics.events.isEmpty)

        bench.clock.advance(to: at(90))
        await bench.until { $0.screen == .set }
        #expect(await bench.haptics.events == [.restEnded])
        #expect(await bench.announcer.announcements == [WatchSessionText.restEndedAnnouncement(nextSet: rest.nextSet)])
    }

    @Test func changedRestReschedulesTheVibration() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(revision: 10, rest: makeRest(endsIn: 90))))
        await bench.clock.waitForSleeper(until: at(90))
        // +30 s sur l'iPhone : nouvelle fin, l'ancienne échéance disparaît.
        await bench.model.receive(message(makeState(revision: 20, rest: makeRest(endsIn: 120))))
        await bench.clock.waitForSleeper(until: at(120))
        #expect(!bench.clock.deadlines.contains(at(90)))

        bench.clock.advance(to: at(90))
        #expect(bench.model.screen == .rest)
        bench.clock.advance(to: at(120))
        await bench.until { $0.screen == .set }
        #expect(await bench.haptics.events == [.restEnded])
    }

    // MARK: Commandes

    @Test func validateSendsTheEditedValuesAndShowsTheReply() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(revision: 10)))
        bench.model.focusedField = .weight
        await bench.model.crown(steps: 1)
        bench.model.focusedField = .reps
        await bench.model.crown(steps: -1)
        let reply = makeState(revision: 20, current: makeSet(setTwo, number: 2), rest: makeRest(endsIn: 90))
        await bench.link.setReply { _ in .state(reply) }

        await bench.model.validate()

        let expected = WatchMessage.command(
            .validate(setID: setOne, weightKg: 72.5, reps: 4, durationSeconds: nil), workout: .running(beganAt: start)
        )
        #expect(await bench.link.sent.last == expected)
        #expect(await bench.link.timeouts.last == .seconds(5))
        #expect(bench.model.state == reply)
        #expect(bench.model.screen == .rest)
        #expect(bench.model.editedWeightKg == nil)
        #expect(bench.model.editedReps == nil)
        #expect(!bench.model.isSending)
        #expect(await bench.haptics.events == [.validated])
    }

    @Test func missingValueBlocksValidateUntilTheCrownSetsIt() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(current: makeSet(weightKg: nil, lastWeightKg: 60))))
        await bench.model.validate()
        #expect(await bench.commands().isEmpty)

        bench.model.focusedField = .weight
        await bench.model.crown(steps: 1)
        #expect(bench.model.editedWeightKg == 62.5)
        await bench.model.validate()
        #expect(await bench.commands() == [.validate(setID: setOne, weightKg: 62.5, reps: 5, durationSeconds: nil)])
    }

    @Test func crownStepsInTheDisplayedUnit() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(current: makeSet(weightKg: 61.2349), unit: .lb)))
        bench.model.focusedField = .weight
        await bench.model.crown(steps: 1)
        // 135 lb + 5,5 lb (2,5 kg affichés en livres).
        #expect(abs((bench.model.editedWeightKg ?? 0) * 2.204_622_621_848_776 - 140.5) < 0.001)
    }

    @Test func noReplyWithinFiveSecondsShowsNotSent() async {
        let bench = await Bench()
        let state = makeState(rest: makeRest(endsIn: 90))
        await bench.model.receive(message(state))
        await bench.link.setReply { _ in nil }

        await bench.model.skipRest()

        #expect(await bench.commands() == [.skipRest(restStartedAt: start)])
        #expect(await bench.link.timeouts.last == .seconds(5))
        #expect(bench.model.lastError == WatchSessionText.notSent)
        #expect(bench.model.state == state)
        #expect(!bench.model.isSending)
        #expect(bench.model.canSendCommands)
    }

    @Test func unreachableDisablesCommandsAndSendsNothing() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(rest: makeRest(endsIn: 90))))
        await bench.model.reachabilityChanged(false)
        #expect(!bench.model.isReachable)
        #expect(!bench.model.canSendCommands)

        await bench.model.validate()
        await bench.model.restMinus30()
        await bench.model.restPlus30()
        await bench.model.skipRest()
        #expect(await bench.commands().isEmpty)
    }

    @Test func reachableAgainRequestsTheState() async {
        let bench = await Bench()
        await bench.model.receive(message(makeState(revision: 10)))
        await bench.model.reachabilityChanged(false)
        let fresh = makeState(revision: 30, current: makeSet(setTwo, number: 2))
        await bench.link.setReply { _ in .state(fresh) }

        await bench.model.reachabilityChanged(true)

        #expect(await bench.link.sent.last == .requestState(workout: .running(beganAt: start)))
        #expect(bench.model.state == fresh)
        #expect(bench.model.canSendCommands)
    }

    // MARK: Santé

    @Test func deniedHealthStillShowsTheSession() async {
        let bench = await Bench(workout: StubWatchWorkout(authorization: .denied))
        await bench.model.receive(message(makeState()))
        #expect(bench.model.screen == .set)
        #expect(await bench.workout.begins.isEmpty)
        #expect(bench.model.heartRate == nil)

        await bench.model.validate()
        #expect(await bench.link.sent.last == .command(
            .validate(setID: setOne, weightKg: 70, reps: 5, durationSeconds: nil), workout: .none
        ))
    }

    @Test func undeterminedHealthAsksBeforeTheSession() async {
        let bench = await Bench(workout: StubWatchWorkout(authorization: .notDetermined))
        await bench.model.receive(message(makeState()))
        #expect(bench.model.screen == .healthPermission)
        #expect(await bench.workout.begins.isEmpty)

        await bench.model.requestHealthAuthorization()
        #expect(bench.model.screen == .set)
        #expect(await bench.workout.begins == [start])
    }

    @Test func heartRateFromTheWorkoutIsShown() async {
        let bench = await Bench(workout: StubWatchWorkout(heartRates: [112, 128]))
        await bench.model.receive(message(makeState()))
        await bench.until { $0.heartRate == 128 }
        #expect(await bench.workout.begins == [start])
    }

    // MARK: Fin et oubli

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

        #expect(bench.model.screen == .idle)
        #expect(await bench.workout.discards == 1)
        #expect(await bench.link.transfers == [WatchWorkoutReport(sessionID: sessionA, outcome: .discarded, averageHeartRate: nil,
                                                                   maxHeartRate: nil)])
        #expect(bench.clock.deadlines.isEmpty)
    }
}
