import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// Le 🎯 de l'objectif à long terme en séance (issue #150) : une série de travail validée (normale ou à l'échec) qui atteint
/// pour la première fois l'objectif fixé sur la fiche, à au moins sa charge et ses répétitions. L'objectif est figé au
/// lancement, et seulement s'il n'était pas déjà atteint : la marque ne se pose qu'une fois.
struct LiveSessionLongTermGoalTests {
    private typealias Fix = FinishFixtures
    private let fixture = ActiveSessionFixture()
    /// Fixé le 1er octobre, avant les séances des tests.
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

    // MARK: - En séance

    @Test func onlyTheFirstValidatedSetThatReachesTheGoalIsMarked() {
        // 97,5 × 8, puis 100 × 5 et 100 × 6 : la deuxième série atteint l'objectif la première ; la troisième aussi, sans
        // marque. La quatrième n'est pas validée.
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

    /// La fiche lit la séance enregistrée : sa date « Atteint le … » est celle de la série marquée en séance.
    @Test func theSavedSessionReachesTheGoalOnTheMarkedSet() throws {
        let session = Fix.session([bench([Fix.set(97.5, 8, at: "2026-11-02T08:10"), Fix.set(100, 5, at: "2026-11-02T08:20")],
                                         goal: goal)])
        let saved = session.workoutSession(status: .completed, endedAt: .t2, overallRPE: nil, note: nil, savedAt: .t2)
        let hit = try #require(StrengthTrend.goalReachingSet(goal, sessions: [saved], exercise: LiveFixtures.bench))
        #expect(session.longTermGoalSetIDs == [hit.setID])
        #expect(hit.date == TestClock.date("2026-11-02T08:20"))
    }

    @Test func theFrozenGoalSurvivesTheSnapshot() throws {
        let session = Fix.session([bench([Fix.set(100, 5)], goal: goal)])
        let decoded = try #require(LiveSession.decode(try session.encoded()))
        #expect(decoded.exercises[0].longTermGoal == goal)
    }

    // MARK: - Au lancement

    @Test func startFreezesTheGoalOfTheSettings() async throws {
        try await fixture.seedHistory(LiveFixtures.rampingBench)
        try await saveGoal(goal)
        let session = try await fixture.makeService().start(ActiveSessionFixture.pushLaunch)
        #expect(session.exercises.map(\.longTermGoal) == [goal, nil])
    }

    @Test func aGoalAlreadyReachedBeforeTheSessionIsNotFrozen() async throws {
        // Le 26 octobre, après la fixation de l'objectif : 100 × 5.
        try await fixture.seedHistory([LiveFixtures.done(LiveFixtures.bench, 100, 5)])
        try await saveGoal(goal)
        let session = try await fixture.makeService().start(ActiveSessionFixture.pushLaunch)
        #expect(session.exercises[0].longTermGoal == nil)
    }

    @Test func aGoalReachedOnlyBeforeItWasSetIsStillFrozen() async throws {
        // 100 × 5 le 26 octobre, puis un objectif fixé le 1er novembre : il reste à atteindre.
        try await fixture.seedHistory([LiveFixtures.done(LiveFixtures.bench, 100, 5)])
        let later = LongTermGoal(weightKg: 100, reps: 5, setAt: TestClock.date("2026-11-01T08:00"))
        try await saveGoal(later)
        let session = try await fixture.makeService().start(ActiveSessionFixture.pushLaunch)
        #expect(session.exercises[0].longTermGoal == later)
    }

    @Test func aGoalSetAfterThePastSessionStartIsNotFrozen() {
        let exercise = Fix.bench([])
        let late = LongTermGoal(weightKg: 100, reps: 5, setAt: TestClock.date("2026-11-03T08:00"))
        #expect(LiveExercise.pendingLongTermGoal(late, for: exercise, history: [], start: Fix.start) == nil)
        #expect(LiveExercise.pendingLongTermGoal(goal, for: exercise, history: [], start: Fix.start) == goal)
    }

    @Test func anExerciseWithoutLoadAndRepsHasNoLongTermGoal() {
        // La fiche ne propose l'objectif qu'en charge × répétitions : pas de tractions ni de gainage.
        #expect(LiveExercise.pendingLongTermGoal(goal, for: Fix.pullUp([]), history: [], start: Fix.start) == nil)
        var plank = Fix.bench([])
        plank.tracksDuration = true
        #expect(LiveExercise.pendingLongTermGoal(goal, for: plank, history: [], start: Fix.start) == nil)
    }

    @Test func anAddedExerciseFreezesItsGoalToo() async throws {
        let (service, _) = try await fixture.startPush()
        try await saveGoal(goal, for: LiveFixtures.pullUp)
        try await saveGoal(goal, for: LiveFixtures.pecDeck)
        let added = try await service.newExercises([LiveFixtures.pecDeck, LiveFixtures.pullUp])
        #expect(added.map(\.longTermGoal) == [goal, nil])
    }

    @Test func aReplacementCarriesItsOwnGoalNotTheReplacedOne() async throws {
        // Bench (objectif 100 × 5) remplacé par le pec deck (objectif 60 × 10) : le remplaçant porte le sien.
        let (service, session) = try await fixture.startPush()
        try await saveGoal(goal)
        let pecDeckGoal = LongTermGoal(weightKg: 60, reps: 10, setAt: goal.setAt)
        try await saveGoal(pecDeckGoal, for: LiveFixtures.pecDeck)
        let replacement = try await service.replacement(for: session.exercises[0].id, with: LiveFixtures.pecDeck,
                                                        reason: .machineBusy)
        #expect(replacement?.longTermGoal == pecDeckGoal)
    }

    // MARK: - Récap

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
