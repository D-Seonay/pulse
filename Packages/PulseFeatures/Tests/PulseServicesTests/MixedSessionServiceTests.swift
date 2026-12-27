import Foundation
import PulseDomain
import PulseTestSupport
import Testing

@testable import PulseServices

@Suite(.timeLimit(.minutes(1)))
struct MixedSessionServiceTests {
    typealias Fix = MixedSessionFixture

    // MARK: Start

    @Test func startWritesADraftAndStartsHealthAndActivity() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        let draft = try #require(try await fixture.drafts.load())
        #expect(draft.startedAt == fixture.start && draft.circuit == Fix.circuit && draft.stepEnds.isEmpty)
        #expect(draft.title == "Course + stations" && draft.routineDayID == Fix.day.id && draft.programID == Fix.programID)
        #expect(await fixture.recorder.started.map(\.sessionID) == [draft.sessionID])

        #expect(await fixture.activity.startCount == 1)
        let state = try #require(await fixture.activity.states.first)
        #expect(state.sessionID == draft.sessionID && state.title == "Course + stations")
        #expect(state.stepTitle == "Course" && state.stepDetail == "1 km" && state.nextTitle == "SkiErg")
        #expect(state.stepNumber == 1 && state.stepCount == 6)
        #expect(state.totalTimerStart == fixture.start && state.stepTimerStart == fixture.start && !state.isPaused)
        #expect(state.staleDate == fixture.start.addingTimeInterval(MixedSessionService.activityStaleAfter))

        // The first step is announced from the start.
        #expect(await fixture.announcer.announcements == ["Course, 1 kilomètre"])
        #expect(fixture.analytics.events == [.mixedSessionStarted(steps: 6)])
        #expect(fixture.analytics.events.first?.data["steps"] == .string("1-9"))
        let snapshot = try #require(await fixture.service.current())
        #expect(snapshot.draft == draft && snapshot.progress.currentIndex == 0 && !snapshot.canUndo)
        #expect(fixture.ticks.intervals == [MixedSessionService.tickInterval])
    }

    @Test func startRefusesWhileADraftExists() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        await #expect(throws: MixedSessionError.alreadyRunning) { try await fixture.startSession() }

        // A draft left by a previous launch also blocks the start.
        let leftover = Fix(draft: Fix.draft(stepEnds: [300], updatedAt: Fix.start.addingTimeInterval(300)))
        await #expect(throws: MixedSessionError.alreadyRunning) { try await leftover.startSession() }
        #expect(await leftover.recorder.started.isEmpty)
        #expect(await leftover.activity.states.isEmpty)
    }

    // MARK: Steps

    @Test func advanceRecordsTheSplitAndAnnouncesTheNextStep() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        await fixture.advance(after: 270)
        let snapshot = try #require(await fixture.service.current())
        #expect(snapshot.draft.stepEnds == [270])
        #expect(snapshot.progress.splits.map(\.seconds) == [270] && snapshot.progress.currentIndex == 1)
        #expect(snapshot.canUndo)
        #expect(try await fixture.drafts.load()?.stepEnds == [270])
        #expect(await fixture.announcer.announcements == ["Course, 1 kilomètre", "SkiErg, 1000 mètres"])
        let state = try #require(await fixture.activity.states.last)
        #expect(state.stepTitle == "SkiErg" && state.stepDetail == "1000 m" && state.stepNumber == 2)
        #expect(state.nextTitle == "Wall balls")
        #expect(state.totalTimerStart == fixture.start && state.stepTimerStart == fixture.clock.now)

        await fixture.advance(after: 240)
        #expect(await fixture.announcer.announcements.last == "Wall balls, 100 répétitions")
        #expect(await fixture.activity.states.last?.stepDetail == "100 rép. · 6 kg")

        // Without voice announcements, nothing is said, not even at the start.
        let silent = Fix(announces: false)
        try await silent.startSession()
        await silent.advance(after: 270)
        #expect(await silent.announcer.announcements.isEmpty)
        #expect(try await silent.drafts.load()?.stepEnds == [270])
    }

    @Test func aSecondAdvanceWithinTwoSecondsIsIgnored() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        await fixture.advance(after: 1)
        #expect(await fixture.service.current()?.draft.stepEnds == [])
        await fixture.advance(after: 269)
        await fixture.advance(after: 1.5)
        #expect(await fixture.service.current()?.draft.stepEnds == [270])
        #expect(await fixture.announcer.announcements.count == 2)
        await fixture.advance(after: 0.5)
        #expect(await fixture.service.current()?.draft.stepEnds == [270, 272])
    }

    @Test func undoAfterFiveSecondsIsIgnored() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        await fixture.advance(after: 270)
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(4))
        await fixture.service.undo()
        var snapshot = try #require(await fixture.service.current())
        // Within the window, the step is back as current, as if the tap never happened.
        #expect(snapshot.draft.stepEnds.isEmpty && snapshot.progress.currentIndex == 0 && !snapshot.canUndo)
        #expect(snapshot.progress.currentStepSeconds == 274)
        #expect(try await fixture.drafts.load()?.stepEnds == [])
        #expect(await fixture.activity.states.last?.stepTitle == "Course")

        await fixture.advance(after: 6)
        await fixture.tick(after: 5)
        #expect(await fixture.service.current()?.canUndo == false)
        await fixture.service.undo()
        snapshot = try #require(await fixture.service.current())
        #expect(snapshot.draft.stepEnds == [280])
    }

    @Test func aPauseIsLeftOutOfTheSplitAndBlocksAdvance() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        await fixture.advance(after: 270)
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(30))
        await fixture.service.handle(.pause)
        let paused = try #require(await fixture.activity.states.last)
        #expect(paused.isPaused && paused.totalTimerStart == nil && paused.stepTimerStart == nil && paused.staleDate == nil)
        #expect(paused.frozenTotalSeconds == 300 && paused.frozenStepSeconds == 30)
        #expect(await fixture.recorder.pauseDates == [fixture.start.addingTimeInterval(300)])

        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(60))
        await fixture.service.handle(.advance)
        #expect(await fixture.service.current()?.draft.stepEnds == [270])
        await fixture.service.handle(.resume)
        #expect(await fixture.recorder.resumeDates == [fixture.start.addingTimeInterval(360)])

        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(30))
        await fixture.service.handle(.advance)
        let snapshot = try #require(await fixture.service.current())
        #expect(snapshot.draft.stepEnds == [270, 330])
        let resumed = try #require(await fixture.activity.states.last)
        #expect(resumed.totalTimerStart == fixture.clock.now.addingTimeInterval(-330))
    }

    @Test func ticksSaveTheDraftEveryTenSecondsAndTheActivityEveryFifteen() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        #expect(await fixture.drafts.saveCount == 1)
        await fixture.tick(after: 5)
        #expect(await fixture.drafts.saveCount == 1)
        #expect(await fixture.activity.states.count == 1)
        await fixture.tick(after: 5)
        #expect(await fixture.drafts.saveCount == 2)
        #expect(try await fixture.drafts.load()?.updatedAt == fixture.start.addingTimeInterval(10))
        await fixture.tick(after: 5)
        let state = try #require(await fixture.activity.states.last)
        #expect(await fixture.activity.states.count == 2)
        #expect(state.staleDate == fixture.clock.now.addingTimeInterval(MixedSessionService.activityStaleAfter))
    }

    // MARK: Finish

    @Test func lastAdvanceSavesTheSessionWithOneSetPerStep() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        for split in [270, 240, 300.4, 280, 250, 310.6] { await fixture.advance(after: split) }
        let tap = fixture.clock.now
        await fixture.tick(after: MixedSessionService.undoWindow)
        #expect(await fixture.service.current() == nil)
        #expect(try await fixture.drafts.load() == nil)

        let session = try #require(try await fixture.workouts.session(id: sessionID))
        #expect(session.kind == .strength && session.source == .pulse && session.status == .completed)
        #expect(session.programID == Fix.programID && session.routineDayID == Fix.day.id && session.title == "Course + stations")
        #expect(session.startedAt == fixture.start && session.endedAt == tap)
        #expect(abs((session.durationMinutes ?? 0) - 1_651.0 / 60) < 0.000_1)
        #expect(session.healthKitUUID != nil)
        let sets = session.sets.sorted { $0.order < $1.order }
        #expect(sets.map(\.order) == Array(0..<6))
        let ids = ["running", "skierg", "wall-balls", "running", "skierg", "wall-balls"]
        #expect(sets.map(\.exercise) == ids.map { .content(id: $0) })
        #expect(sets.map(\.exerciseName) == ["Course", "SkiErg", "Wall balls", "Course", "SkiErg", "Wall balls"])
        #expect(sets.allSatisfy { $0.setType == .working })
        #expect(sets.map(\.durationSeconds) == [270, 240, 300, 280, 250, 311])
        #expect(sets.map(\.distanceMeters) == [1_000, 1_000, nil, 1_000, 1_000, nil])
        #expect(sets.map(\.actualReps) == [nil, nil, 100, nil, nil, 100])
        #expect(sets.map(\.actualWeightKg) == [nil, nil, 6, nil, nil, 6])
        #expect(sets[0].completedAt == fixture.start.addingTimeInterval(270))
        #expect(abs(sets[5].completedAt?.timeIntervalSince(tap) ?? 99) < 0.001)

        let entry = try #require(await fixture.recorder.finished.first)
        #expect(entry.sessionID == sessionID && entry.distanceMeters == 2_000 && entry.end == tap)
        #expect(await fixture.activity.endCount == 1)
        #expect(fixture.analytics.events.map(\.name) == ["mixed-session-started", "mixed-session-finished"])
        #expect(fixture.analytics.events.last == .mixedSessionFinished(.completed, steps: 6))
        #expect(fixture.analytics.events.last?.data == ["result": .string("completed"), "steps": .string("1-9")])
    }

    @Test func stopSavingKeepsOnlyCompletedSteps() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        await fixture.advance(after: 270)
        await fixture.advance(after: 240)
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(100))
        await fixture.service.stop(saving: true)
        #expect(await fixture.service.current() == nil)
        #expect(try await fixture.drafts.load() == nil)

        let session = try #require(try await fixture.workouts.session(id: sessionID))
        #expect(session.status == .completed)
        #expect(session.sets.sorted { $0.order < $1.order }.map(\.durationSeconds) == [270, 240])
        // The time spent on the unfinished step still counts toward the session's duration.
        #expect(session.durationMinutes == 610.0 / 60)
        #expect(await fixture.recorder.finished.first?.distanceMeters == 1_000)
        #expect(await fixture.activity.endCount == 1)
        #expect(fixture.analytics.events.last == .mixedSessionFinished(.stopped, steps: 2))
    }

    @Test func stopDiscardingSavesNothing() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        await fixture.advance(after: 270)
        await fixture.service.stop(saving: false)
        #expect(await fixture.service.current() == nil)
        #expect(try await fixture.drafts.load() == nil)
        #expect(try await fixture.workouts.sessions(from: .distantPast, to: .distantFuture).isEmpty)
        #expect(await fixture.recorder.finished.isEmpty)
        #expect(await fixture.recorder.saved.isEmpty)
        #expect(await fixture.recorder.discardCount == 1)
        #expect(await fixture.activity.endCount == 1)
        #expect(fixture.analytics.events.map(\.name) == ["mixed-session-started"])
    }

    @Test func healthFailureStillSavesTheSession() async throws {
        let fixture = Fix(recorder: StubRunWorkoutRecorder(failsOnWrite: true))
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        for _ in 0..<6 { await fixture.advance(after: 200) }
        await fixture.tick(after: MixedSessionService.undoWindow)
        let session = try #require(try await fixture.workouts.session(id: sessionID))
        #expect(session.healthKitUUID == nil && session.sets.count == 6)
        #expect(try await fixture.drafts.load() == nil)

        // Health denied: no workout, and nothing keeps the app awake, so the activity is stale only after hours.
        let denied = Fix(recorder: StubRunWorkoutRecorder(access: .denied))
        try await denied.startSession()
        #expect(await denied.recorder.started.isEmpty)
        let state = try #require(await denied.activity.states.first)
        #expect(state.staleDate == denied.start.addingTimeInterval(MixedSessionService.unrecordedActivityStaleAfter))
        for _ in 0..<6 { await denied.advance(after: 200) }
        await denied.tick(after: MixedSessionService.undoWindow)
        #expect(try await denied.workouts.sessions(from: .distantPast, to: .distantFuture).count == 1)
    }

}

extension MixedSessionServiceTests {
    // MARK: Recovery

    @Test func reattachResumesOnTheSameStep() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        await fixture.advance(after: 270)
        await fixture.advance(after: 240)
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(30))

        // The process dies; the next launch finds the draft and the HealthKit workout still running.
        let activity = StubMixedActivityController()
        let relaunched = fixture.relaunched(recorder: StubRunWorkoutRecorder(recoverable: true), activity: activity)
        let offer = try #require(await relaunched.recoveryOffer())
        #expect(offer.stepEnds == [270, 510])
        #expect(await relaunched.reattach())
        let snapshot = try #require(await relaunched.current())
        #expect(snapshot.progress.currentIndex == 2 && snapshot.progress.currentStepSeconds == 30 && !snapshot.canUndo)
        let state = try #require(await activity.states.last)
        #expect(state.stepTitle == "Wall balls" && state.stepNumber == 3 && state.frozenTotalSeconds == 540)
        #expect(await activity.startCount == 0)

        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(270))
        await relaunched.advance()
        #expect(await relaunched.current()?.draft.stepEnds == [270, 510, 810])
    }

    /// « Terminer » from the Live Activity, suspended on HealthKit while the app opens: the recovery waits for the finish and
    /// neither offers, reattaches, saves nor drops the session being saved.
    @Test func recoveryWaitsForAFinishInProgress() async throws {
        let gate = Gate()
        let fixture = Fix(finishGate: gate)
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        for _ in 0..<6 { await fixture.advance(after: 200) }
        // « Terminer » again from the Live Activity, once the 2 s guard has passed: the session is saved at once.
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(2))
        let finishing = Task { await fixture.service.handle(.advance) }
        await gate.waitForArrival()

        #expect(await fixture.service.recoveryOffer() == nil)
        #expect(await !fixture.service.reattach())
        await fixture.service.saveInterrupted()
        await fixture.service.discardInterrupted()
        #expect(await fixture.recorder.discardCount == 0)
        #expect(try await fixture.drafts.load() != nil)

        await gate.open()
        await finishing.value
        #expect(try await fixture.workouts.session(id: sessionID)?.sets.count == 6)
        #expect(try await fixture.drafts.load() == nil)
        #expect(await fixture.recorder.finished.count == 1)
        #expect(await fixture.recorder.saved.isEmpty)
        #expect(await fixture.recorder.discardCount == 0)
        #expect(await fixture.activity.endAllCount == 0)
        #expect(fixture.analytics.events.map(\.name) == ["mixed-session-started", "mixed-session-finished"])
        #expect(await fixture.service.recoveryOffer() == nil)
    }

    @Test func anInterruptedSessionIsSavedWithItsCompletedSteps() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        await fixture.advance(after: 270)
        await fixture.advance(after: 240)

        // The next launch comes hours later, with no HealthKit workout left: the draft is too old to resume.
        fixture.clock.set(date: fixture.clock.now.addingTimeInterval(5 * 3_600))
        let recorder = StubRunWorkoutRecorder()
        let activity = StubMixedActivityController()
        let relaunched = fixture.relaunched(recorder: recorder, activity: activity)
        #expect(await relaunched.recoveryOffer() != nil)
        #expect(await !relaunched.reattach())
        await relaunched.saveInterrupted()
        let session = try #require(try await fixture.workouts.session(id: sessionID))
        #expect(session.sets.count == 2 && session.healthKitUUID != nil)
        #expect(await recorder.saved.count == 1)
        #expect(await activity.endAllCount == 1)
        #expect(try await fixture.drafts.load() == nil)
        #expect(await relaunched.recoveryOffer() == nil)

        let other = Fix(draft: Fix.draft(stepEnds: [300], updatedAt: Fix.start.addingTimeInterval(320)))
        await other.service.discardInterrupted()
        #expect(try await other.drafts.load() == nil)
        #expect(try await other.workouts.sessions(from: .distantPast, to: .distantFuture).isEmpty)
    }

    @Test func completeRecapWritesTheRPEAndTheNote() async throws {
        let fixture = Fix()
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        for _ in 0..<6 { await fixture.advance(after: 200) }
        await fixture.tick(after: MixedSessionService.undoWindow)
        await fixture.service.completeRecap(sessionID: sessionID, rpe: 8, note: "  Sled lourd  ")
        let session = try #require(try await fixture.workouts.session(id: sessionID))
        #expect(session.overallRPE == 8 && session.note == "Sled lourd")
    }

    @Test func recapComparesWithThePreviousSessionOfTheSameDay() async throws {
        let workouts = InMemoryWorkoutRepository()
        try await workouts.save(Self.mixedSession(day: Fix.day.id, daysBefore: 7, loads: [:]))
        let fixture = Fix(workouts: workouts)
        try await fixture.startSession()
        let sessionID = try #require(await fixture.service.current()?.draft.sessionID)
        for split in [190, 210, 200, 200, 195, 205] { await fixture.advance(after: TimeInterval(split)) }
        await fixture.tick(after: MixedSessionService.undoWindow)
        let recap = try #require(await fixture.service.recap(sessionID: sessionID, circuit: Fix.circuit))
        #expect(recap.rows.map(\.deltaSeconds) == [-10, 10, 0, 0, -5, 5])
        #expect(recap.totalSeconds == 1_200 && recap.totalDeltaSeconds == 0)
    }

    // MARK: Loads

    @Test func lastLoadsComeFromThePreviousSessionOfTheSameDay() async throws {
        let workouts = InMemoryWorkoutRepository()
        let day = Fix.day.id
        try await workouts.save(Self.mixedSession(day: day, daysBefore: 14, loads: [2: 4, 5: 4]))
        try await workouts.save(Self.mixedSession(day: day, daysBefore: 7, loads: [2: 9, 5: 10]))
        try await workouts.save(Self.mixedSession(day: day, daysBefore: 1, status: .abandoned, loads: [2: 20]))
        try await workouts.save(Self.mixedSession(day: UUID(), daysBefore: 2, loads: [2: 30]))
        let fixture = Fix(workouts: workouts)
        #expect(await fixture.service.lastLoads(routineDayID: day, circuit: Fix.circuit) == [2: 9])
        #expect(await fixture.service.lastLoads(routineDayID: UUID(), circuit: Fix.circuit).isEmpty)
    }

    /// A completed mixed session of `day`, every step done in 200 s, with these loads by sequence index.
    private static func mixedSession(day: UUID, daysBefore: Double, status: SessionStatus = .completed,
                                     loads: [Int: Double]) -> WorkoutSession {
        let startedAt = Fix.start.addingTimeInterval(-daysBefore * 86_400)
        let sets = Fix.circuit.sequence.enumerated().map { order, position in
            WorkoutSet(order: order, exercise: .content(id: position.step.exerciseID), exerciseName: position.step.exerciseID,
                       setType: .working, actualWeightKg: loads[order], durationSeconds: 200)
        }
        return WorkoutSession(startedAt: startedAt, kind: .strength, source: .pulse, status: status, routineDayID: day,
                              title: Fix.day.name, sets: sets, createdAt: startedAt, updatedAt: startedAt)
    }
}
