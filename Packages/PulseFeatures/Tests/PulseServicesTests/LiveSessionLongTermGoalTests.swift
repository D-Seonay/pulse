import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// The 🎯 of the long-term goal in session (issue #150): a validated working set (normal or to failure) that reaches for the
/// first time the goal set on the detail screen, at least its load and its reps. The goal is frozen at launch, and only if it
/// was not already reached: the mark is placed only once.
struct LiveSessionLongTermGoalTests {
    private typealias Fix = FinishFixtures
    private let fixture = ActiveSessionFixture()
    /// Set on October 1, before the sessions of the tests.
    private let goal = LongTermGoal(weightKg: 100, reps: 5, setAt: TestClock.date("2026-10-01T08:00"))

    private func bench(_ sets: [LiveSet], goal: LongTermGoal?) -> LiveExercise {
        var exercise = Fix.bench(sets)
        exercise.longTermGoal = goal
        return exercise
    }

    private func marks(_ session: LiveSession) -> [[Bool]] {
        let hits = session.longTermGoalSetIDs
        return session.exercises.map { $0.sets.map { hits.contains($0.id) } }
    }

    private func saveGoal(_ goal: LongTermGoal?, for reference: ExerciseReference = LiveFixtures.bench) async throws {
        try await fixture.settings.save(ExerciseSettings(exercise: reference, longTermGoal: goal, createdAt: .t0, updatedAt: .t0))
    }

    // MARK: - In session

    @Test func onlyTheFirstValidatedSetThatReachesTheGoalIsMarked() {
        // 97.5 × 8, then 100 × 5 and 100 × 6: the second set reaches the goal first; the third does too, without a
        // mark. The fourth is not validated.
        let session = Fix.session([bench([Fix.set(97.5, 8, at: "2026-11-02T08:10"), Fix.set(100, 5, at: "2026-11-02T08:20"),
                                          Fix.set(100, 6, at: "2026-11-02T08:30"), Fix.set(105, 5)], goal: goal)])
        #expect(marks(session) == [[false, true, false, false]])
    }

    @Test func aFailureSetCountsButNotAWarmupOrADropSet() {
        let session = Fix.session([bench([Fix.set(100, 5, type: .warmup, at: "2026-11-02T08:05"),
                                          Fix.set(100, 6, type: .drop, at: "2026-11-02T08:10"),
                                          Fix.set(100, 5, type: .failure, at: "2026-11-02T08:20")], goal: goal)])
        #expect(marks(session) == [[false, false, true]])
    }

    @Test func belowTheLoadOrTheRepsNothingIsMarked() {
        let session = Fix.session([bench([Fix.set(97.5, 12, at: "2026-11-02T08:10"), Fix.set(100, 4, at: "2026-11-02T08:20")],
                                         goal: goal)])
        #expect(marks(session) == [[false, false]])
    }

    @Test func withoutAFrozenGoalNothingIsMarked() {
        let session = Fix.session([bench([Fix.set(120, 5, at: "2026-11-02T08:10")], goal: nil)])
        #expect(session.longTermGoalSetIDs.isEmpty)
    }

    @Test func anExerciseDoneTwiceIsMarkedOnceInTheSession() {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:10")], goal: goal),
                                   bench([Fix.set(100, 5, at: "2026-11-02T08:40")], goal: goal)])
        #expect(marks(session) == [[true], [false]])
    }

    /// The detail screen reads the saved session: its « Atteint le … » date is that of the set marked in session.
    @Test func theSavedSessionReachesTheGoalOnTheMarkedSet() throws {
        let session = Fix.session([bench([Fix.set(97.5, 8, at: "2026-11-02T08:10"), Fix.set(100, 5, at: "2026-11-02T08:20")],
                                         goal: goal)])
        let saved = session.workoutSession(status: .completed, endedAt: .t2, overallRPE: nil, note: nil, savedAt: .t2)
        let hit = try #require(StrengthTrend.goalReachingSet(goal, sessions: [saved], exercise: LiveFixtures.bench))
        #expect(session.longTermGoalSetIDs == [hit.setID])
        #expect(hit.date == TestClock.date("2026-11-02T08:20"))
    }

    /// A set validated before the goal was set does not count, as on the detail screen (`completedAt >= setAt`).
    @Test func aSetValidatedBeforeTheGoalWasSetIsNotMarked() {
        let late = LongTermGoal(weightKg: 100, reps: 5, setAt: TestClock.date("2026-11-02T08:30"))
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:20"), Fix.set(100, 5, at: "2026-11-02T08:40")],
                                         goal: late)])
        #expect(marks(session) == [[false, true]])
    }

    /// An unchecked set loses the mark, which moves to the next set that reaches the goal.
    @Test func uncheckingTheMarkedSetMovesTheMarkToTheNextOne() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:20"), Fix.set(100, 5, at: "2026-11-02T08:30")],
                                         goal: goal)])
        #expect(marks(session) == [[true, false]])
        let exercise = session.exercises[0]
        let unchecked = try await fixture.resume(session).apply(.unvalidate(exercise: exercise.id, set: exercise.sets[0].id))
        #expect(marks(unchecked) == [[false, true]])
    }

    /// A session in progress saved before the update does not have the `longTermGoal` key: it is read back, without a goal.
    @Test func aSessionSavedBeforeLongTermGoalsStillDecodes() throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:20")], goal: goal)])
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(session)) as? [String: Any])
        var exercises = try #require(json["exercises"] as? [[String: Any]])
        #expect(exercises[0].removeValue(forKey: "longTermGoal") != nil)
        json["exercises"] = exercises
        let decoded = try JSONDecoder().decode(LiveSession.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.exercises[0].longTermGoal == nil)
        #expect(decoded.exercises[0].sets.count == 1)
        #expect(decoded.longTermGoalSetIDs.isEmpty)
    }

    @Test func theFrozenGoalSurvivesTheSnapshot() throws {
        let session = Fix.session([bench([Fix.set(100, 5)], goal: goal)])
        let decoded = try #require(LiveSession.decode(try session.encoded()))
        #expect(decoded.exercises[0].longTermGoal == goal)
    }

    // MARK: - At launch

    @Test func startFreezesTheGoalOfTheSettings() async throws {
        try await fixture.seedHistory(LiveFixtures.rampingBench)
        try await saveGoal(goal)
        let session = try await fixture.makeService().start(ActiveSessionFixture.pushLaunch)
        #expect(session.exercises.map(\.longTermGoal) == [goal, nil])
    }

    @Test func aGoalAlreadyReachedBeforeTheSessionIsNotFrozen() async throws {
        // October 26, after the goal was set: 100 × 5.
        try await fixture.seedHistory([LiveFixtures.done(LiveFixtures.bench, 100, 5)])
        try await saveGoal(goal)
        let session = try await fixture.makeService().start(ActiveSessionFixture.pushLaunch)
        #expect(session.exercises[0].longTermGoal == nil)
    }

    @Test func aGoalReachedOnlyBeforeItWasSetIsStillFrozen() async throws {
        // 100 × 5 on October 26, then a goal set on November 1: it remains to be reached.
        try await fixture.seedHistory([LiveFixtures.done(LiveFixtures.bench, 100, 5)])
        let later = LongTermGoal(weightKg: 100, reps: 5, setAt: TestClock.date("2026-11-01T08:00"))
        try await saveGoal(later)
        let session = try await fixture.makeService().start(ActiveSessionFixture.pushLaunch)
        #expect(session.exercises[0].longTermGoal == later)
    }

    /// The one-day margin: a session started just before the goal was set, with a set validated after it, reaches the goal and counts for
    /// the detail screen; the goal is therefore already reached and is not frozen.
    @Test func aSessionStartedJustBeforeTheGoalWithASetAfterItAlreadyReachesIt() async throws {
        let before = TestClock.date("2026-10-01T07:30")
        let set = WorkoutSet(order: 0, exercise: LiveFixtures.bench, exerciseName: "x", setType: .working, actualWeightKg: 100,
                             actualReps: 5, completedAt: TestClock.date("2026-10-01T08:15"))
        try await fixture.workouts.save(WorkoutSession(startedAt: before, kind: .strength, source: .pulse, status: .completed,
                                                       title: "Push", sets: [set], createdAt: before, updatedAt: before))
        try await saveGoal(goal)
        let session = try await fixture.makeService().start(ActiveSessionFixture.pushLaunch)
        #expect(session.exercises[0].longTermGoal == nil)
    }

    /// A session entered after the fact (October 28, 18:00 to 19:05), with a goal set at 18:30: it is frozen, and only a set whose
    /// recorded time (spread over the session) is after the goal date marks it, as the detail screen will find it.
    @Test func aPastEntryFreezesAGoalSetDuringItAndMarksTheSetTheSheetWillFind() async throws {
        let interval = DateInterval(start: TestClock.date("2026-10-28T18:00"), end: TestClock.date("2026-10-28T19:05"))
        let launch = SessionLaunch.past(LiveFixtures.day([LiveFixtures.exercise(LiveFixtures.bench, order: 0, sets: 3)]),
                                        programID: nil, interval: interval)
        let during = LongTermGoal(weightKg: 100, reps: 5, setAt: TestClock.date("2026-10-28T18:30"))
        try await saveGoal(during)
        let service = fixture.makeService()
        var session = try await service.start(launch)
        #expect(session.exercises[0].longTermGoal == during)
        let exercise = session.exercises[0]
        for set in exercise.sets where set.setType != .warmup {
            _ = try await service.apply(.edit(exercise: exercise.id, set: set.id, weightKg: .some(100), reps: .some(5)))
            session = try await service.apply(.validate(exercise: exercise.id, set: set.id))
        }
        // Three sets spread at 18:21, 18:43 and 19:05: the first one precedes the goal being set.
        let hits = session.longTermGoalSetIDs
        #expect(session.exercises[0].sets.filter { $0.setType != .warmup }.map { hits.contains($0.id) } == [false, true, false])
        let saved = session.workoutSession(status: .completed, endedAt: interval.end, overallRPE: nil, note: nil,
                                           savedAt: fixture.clock.now)
        let hit = try #require(StrengthTrend.goalReachingSet(during, sessions: [saved], exercise: LiveFixtures.bench))
        #expect(session.longTermGoalSetIDs == [hit.setID])
    }

    @Test func anExerciseWithoutLoadAndRepsHasNoLongTermGoal() {
        // The detail screen offers the goal only as load × reps: no pull-ups or planks.
        #expect(LiveExercise.pendingLongTermGoal(goal, for: Fix.pullUp([]), history: []) == nil)
        var plank = Fix.bench([])
        plank.tracksDuration = true
        #expect(LiveExercise.pendingLongTermGoal(goal, for: plank, history: []) == nil)
        #expect(LiveExercise.pendingLongTermGoal(goal, for: Fix.bench([]), history: []) == goal)
    }

    @Test func anAddedExerciseFreezesItsGoalToo() async throws {
        let (service, _) = try await fixture.startPush()
        try await saveGoal(goal, for: LiveFixtures.pullUp)
        try await saveGoal(goal, for: LiveFixtures.pecDeck)
        let added = try await service.newExercises([LiveFixtures.pecDeck, LiveFixtures.pullUp])
        #expect(added.map(\.longTermGoal) == [goal, nil])
    }

    @Test func aReplacementCarriesItsOwnGoalNotTheReplacedOne() async throws {
        // Bench (goal 100 × 5) replaced by the pec deck (goal 60 × 10): the replacement carries its own.
        let (service, session) = try await fixture.startPush()
        try await saveGoal(goal)
        let pecDeckGoal = LongTermGoal(weightKg: 60, reps: 10, setAt: goal.setAt)
        try await saveGoal(pecDeckGoal, for: LiveFixtures.pecDeck)
        let replacement = try await service.replacement(for: session.exercises[0].id, with: LiveFixtures.pecDeck,
                                                        reason: .machineBusy)
        #expect(replacement?.longTermGoal == pecDeckGoal)
    }

    // MARK: - Detail screen opened in session

    /// Scenario A: goal set during the session, at 08:30. Closing the detail screen freezes it; the 08:40 set marks it, not the
    /// 08:20 one, as on the detail screen.
    @Test func aGoalSetDuringTheSessionIsFrozenWhenTheSheetCloses() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:20"), Fix.set(100, 5, at: "2026-11-02T08:40")],
                                         goal: nil)])
        let service = try await fixture.resume(session)
        let late = LongTermGoal(weightKg: 100, reps: 5, setAt: TestClock.date("2026-11-02T08:30"))
        try await saveGoal(late)
        let refreshed = try await service.refreshLongTermGoals()
        #expect(refreshed.exercises[0].longTermGoal == late)
        #expect(marks(refreshed) == [[false, true]])
        #expect(try await fixture.stored()?.exercises[0].longTermGoal == late)
        let recap = try await service.recap(endedAt: fixture.clock.now)
        #expect(recap.longTermGoals == [ReachedLongTermGoal(exerciseName: "Développé couché à la barre", goal: late)])
    }

    /// Scenario B: goal raised to 105 × 5 during the session. The 100 × 5 no longer reaches it: no flag, no recap line.
    @Test func aGoalRaisedDuringTheSessionReplacesTheFrozenOne() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:40")], goal: goal)])
        let service = try await fixture.resume(session)
        let raised = LongTermGoal(weightKg: 105, reps: 5, setAt: TestClock.date("2026-11-02T08:30"))
        try await saveGoal(raised)
        let refreshed = try await service.refreshLongTermGoals()
        #expect(refreshed.exercises[0].longTermGoal == raised)
        #expect(refreshed.longTermGoalSetIDs.isEmpty)
        #expect(try await service.recap(endedAt: fixture.clock.now).longTermGoals.isEmpty)
    }

    /// A goal removed during the session: no frozen goal anymore, no flag.
    @Test func aGoalRemovedDuringTheSessionIsDropped() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:40")], goal: goal)])
        let service = try await fixture.resume(session)
        try await saveGoal(nil)
        let refreshed = try await service.refreshLongTermGoals()
        #expect(refreshed.exercises[0].longTermGoal == nil)
        #expect(refreshed.longTermGoalSetIDs.isEmpty)
    }

    /// Nothing changed on the detail screen: the session stays the same, `lastActionAt` included.
    @Test func closingTheSheetWithoutChangeKeepsTheSession() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:40")], goal: goal)])
        let service = try await fixture.resume(session)
        try await saveGoal(goal)
        #expect(try await service.refreshLongTermGoals() == session)
    }

    // MARK: - Recap

    @Test func theRecapNamesTheReachedLongTermGoal() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:20")], goal: goal),
                                   Fix.pecDeck([Fix.set(40, 10, at: "2026-11-02T08:30")])])
        let recap = try await fixture.resume(session).recap(endedAt: fixture.clock.now)
        #expect(recap.longTermGoals == [ReachedLongTermGoal(exerciseName: "Développé couché à la barre", goal: goal)])
        #expect(recap.longTermGoals.first?.text == "Objectif à long terme atteint : Développé couché à la barre, 100 kg × 5")
        #expect(recap.longTermGoals.first?.spokenText
                == "Objectif à long terme atteint : Développé couché à la barre, 100 kilos, 5 répétitions")
    }

    @Test func theRecapSaysNothingWhenTheGoalIsMissed() async throws {
        let session = Fix.session([bench([Fix.set(97.5, 8, at: "2026-11-02T08:20")], goal: goal)])
        let recap = try await fixture.resume(session).recap(endedAt: fixture.clock.now)
        #expect(recap.longTermGoals.isEmpty)
    }
}
