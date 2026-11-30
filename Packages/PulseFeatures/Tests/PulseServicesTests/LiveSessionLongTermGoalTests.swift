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

    /// Une série validée avant la fixation ne compte pas, comme sur la fiche (`completedAt >= setAt`).
    @Test func aSetValidatedBeforeTheGoalWasSetIsNotMarked() {
        let late = LongTermGoal(weightKg: 100, reps: 5, setAt: TestClock.date("2026-11-02T08:30"))
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:20"), Fix.set(100, 5, at: "2026-11-02T08:40")],
                                         goal: late)])
        #expect(marks(session) == [[false, true]])
    }

    /// Une série décochée perd la marque, qui passe à la série suivante qui atteint l'objectif.
    @Test func uncheckingTheMarkedSetMovesTheMarkToTheNextOne() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:20"), Fix.set(100, 5, at: "2026-11-02T08:30")],
                                         goal: goal)])
        #expect(marks(session) == [[true, false]])
        let exercise = session.exercises[0]
        let unchecked = try await fixture.resume(session).apply(.unvalidate(exercise: exercise.id, set: exercise.sets[0].id))
        #expect(marks(unchecked) == [[false, true]])
    }

    /// Une séance en cours enregistrée avant la mise à jour n'a pas la clé `longTermGoal` : elle se relit, sans objectif.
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

    /// La marge d'un jour : une séance commencée juste avant la fixation, dont une série validée après l'atteint, compte pour
    /// la fiche ; l'objectif est donc déjà atteint et n'est pas figé.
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

    /// Une séance saisie après coup (28 octobre, 18 h à 19 h 05), avec un objectif fixé à 18 h 30 : il est figé, et seule une
    /// série dont l'heure enregistrée (répartie sur la séance) suit la fixation le marque, comme la fiche la retrouvera.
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
        // Trois séries réparties à 18 h 21, 18 h 43 et 19 h 05 : la première précède la fixation.
        let hits = session.longTermGoalSetIDs
        #expect(session.exercises[0].sets.filter { $0.setType != .warmup }.map { hits.contains($0.id) } == [false, true, false])
        let saved = session.workoutSession(status: .completed, endedAt: interval.end, overallRPE: nil, note: nil,
                                           savedAt: fixture.clock.now)
        let hit = try #require(StrengthTrend.goalReachingSet(during, sessions: [saved], exercise: LiveFixtures.bench))
        #expect(session.longTermGoalSetIDs == [hit.setID])
    }

    @Test func anExerciseWithoutLoadAndRepsHasNoLongTermGoal() {
        // La fiche ne propose l'objectif qu'en charge × répétitions : pas de tractions ni de gainage.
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
        // Bench (objectif 100 × 5) remplacé par le pec deck (objectif 60 × 10) : le remplaçant porte le sien.
        let (service, session) = try await fixture.startPush()
        try await saveGoal(goal)
        let pecDeckGoal = LongTermGoal(weightKg: 60, reps: 10, setAt: goal.setAt)
        try await saveGoal(pecDeckGoal, for: LiveFixtures.pecDeck)
        let replacement = try await service.replacement(for: session.exercises[0].id, with: LiveFixtures.pecDeck,
                                                        reason: .machineBusy)
        #expect(replacement?.longTermGoal == pecDeckGoal)
    }

    // MARK: - Fiche ouverte en séance

    /// Scénario A : objectif fixé pendant la séance, à 8 h 30. Fermer la fiche le fige ; la série de 8 h 40 le marque, pas
    /// celle de 8 h 20, comme sur la fiche.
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

    /// Scénario B : objectif monté à 105 × 5 pendant la séance. Le 100 × 5 ne l'atteint plus : ni drapeau, ni ligne du récap.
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

    /// Un objectif retiré pendant la séance : plus d'objectif figé, plus de drapeau.
    @Test func aGoalRemovedDuringTheSessionIsDropped() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:40")], goal: goal)])
        let service = try await fixture.resume(session)
        try await saveGoal(nil)
        let refreshed = try await service.refreshLongTermGoals()
        #expect(refreshed.exercises[0].longTermGoal == nil)
        #expect(refreshed.longTermGoalSetIDs.isEmpty)
    }

    /// Rien n'a changé sur la fiche : la séance reste la même, `lastActionAt` compris.
    @Test func closingTheSheetWithoutChangeKeepsTheSession() async throws {
        let session = Fix.session([bench([Fix.set(100, 5, at: "2026-11-02T08:40")], goal: goal)])
        let service = try await fixture.resume(session)
        try await saveGoal(goal)
        #expect(try await service.refreshLongTermGoals() == session)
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
