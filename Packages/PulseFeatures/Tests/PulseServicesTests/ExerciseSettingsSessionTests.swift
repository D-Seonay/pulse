import Foundation
import PulseDomain
@testable import PulseServices
import Testing

/// Les réglages par exercice en séance (issue #153) : progression et RPE coupés, barre devinée ou retenue.
struct ExerciseSettingsSessionTests {
    private typealias Fix = LiveFixtures
    private let curl = ExerciseReference.content(id: "ez-bar-preacher-curl")

    private func settings(_ reference: ExerciseReference, bar: BarType? = nil, rpe: Bool = true,
                          progression: Bool = true) -> [ExerciseReference: ExerciseSettings] {
        [reference: ExerciseSettings(exercise: reference, barType: bar, rpeEnabled: rpe, progressionEnabled: progression,
                                     createdAt: .t0, updatedAt: .t0)]
    }

    private func rated(_ set: WorkoutSet, _ rpe: Double) -> WorkoutSet {
        var rated = set
        rated.rpe = rpe
        return rated
    }

    // MARK: - Progression

    @Test func withoutProgressionTheFieldsRepeatLastTime() throws {
        // 60 × 12 sur les trois séries : la progression proposerait une hausse.
        let flat = [Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 11)]
        let session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil), history: [Fix.bench: flat],
                                  settings: settings(Fix.bench, progression: false))
        let bench = try #require(session.exercises.first)
        #expect(bench.sets.map(\.proposed.weightKg) == [60, 60, 60])
        #expect(bench.sets.map(\.proposed.reps) == [12, 12, 11])
        #expect(bench.sets.allSatisfy { !$0.proposed.isIncrease })
        #expect(bench.dayNote == nil)
        #expect(session.appliedAdjustments.isEmpty)
    }

    @Test func withoutProgressionOrHistoryTheRoutineRangeIsUsed() throws {
        let session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench, sets: 2, reps: 6...8)]), nil),
                                  settings: settings(Fix.bench, progression: false))
        let bench = try #require(session.exercises.first)
        #expect(bench.sets.map(\.proposed.reps) == [6, 6])
        #expect(bench.sets.map(\.proposed.weightKg) == [nil, nil])
    }

    /// Choix assumé : la décharge et la récupération restent prioritaires sur un réglage d'exercice. Progression coupée, les
    /// charges d'une semaine de décharge baissent quand même de 10 %, et une séance allégée garde ses séries en moins.
    @Test func withoutProgressionTheDeloadAndTheRecoveryStillApply() throws {
        let flat = [Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 11)]
        let day = Fix.day([Fix.exercise(Fix.bench)])
        let deload = SessionLaunch.routine(day, programID: nil, recovery: nil, originalChosen: false,
                                           profile: UserProfile(createdAt: .t0, updatedAt: .t0),
                                           deload: .active(since: .t0, until: .t0.addingTimeInterval(7 * 86_400)))
        let lowered = try #require(Fix.session(deload, history: [Fix.bench: flat],
                                               settings: settings(Fix.bench, progression: false)).exercises.first)
        #expect(lowered.sets.map(\.proposed.weightKg) == [55, 55])
        #expect(lowered.sets.allSatisfy { !$0.proposed.isIncrease })

        let tired = try #require(Fix.session(Fix.launch(day, .moderateFatigue), history: [Fix.bench: flat],
                                             settings: settings(Fix.bench, progression: false)).exercises.first)
        #expect(tired.sets.map(\.proposed.weightKg) == [60, 60])
        #expect(tired.sets.map(\.proposed.reps) == [12, 12])
    }

    @Test func withProgressionTheSameHistoryIsIncreased() throws {
        let flat = [Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 12)]
        let session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil), history: [Fix.bench: flat])
        #expect(try #require(session.exercises.first).sets.contains { $0.proposed.isIncrease })
    }

    // MARK: - RPE

    @Test func rpeIsAskedUnlessTheExerciseTurnsItOff() throws {
        let day = Fix.day([Fix.exercise(Fix.bench), Fix.exercise(Fix.pecDeck, order: 1)])
        let session = Fix.session(Fix.launch(day, nil), settings: settings(Fix.pecDeck, rpe: false))
        #expect(session.exercises.map(\.asksRPE) == [true, false])
    }

    /// RPE coupé : ni plafond de RPE, ni « RPE 7,5 max » dans la note du jour, même un jour de fatigue.
    @Test func aTurnedOffRPEShowsNoRPECap() throws {
        let day = Fix.day([Fix.exercise(Fix.bench, rpe: 8, rest: 120)])
        let history = [Fix.bench: Fix.rampingBench]
        let asked = try #require(Fix.session(Fix.launch(day, .moderateFatigue), history: history).exercises.first)
        #expect(asked.rpeCap == 7.5 && asked.dayNote?.contains("RPE 7,5 max") == true)
        let off = try #require(Fix.session(Fix.launch(day, .moderateFatigue), history: history,
                                           settings: settings(Fix.bench, rpe: false)).exercises.first)
        #expect(off.rpeCap == nil)
        #expect(off.dayNote == "Même charge, une série en moins, repos 2:45")
    }

    @Test func aTurnedOffRPEDoesNotHoldBackTheProgression() throws {
        // RPE 9,5 la dernière fois : la hausse attend, sauf si le RPE de l'exercice est coupé.
        let hard = [Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 12)].map { rated($0, 9.5) }
        let launch = Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil)
        let held = Fix.session(launch, history: [Fix.bench: hard])
        #expect(try #require(held.exercises.first).sets.allSatisfy { !$0.proposed.isIncrease })
        let ignored = Fix.session(launch, history: [Fix.bench: hard], settings: settings(Fix.bench, rpe: false))
        #expect(try #require(ignored.exercises.first).sets.contains { $0.proposed.isIncrease })
    }

    // MARK: - Barre

    @Test func barIsGuessedOrRemembered() throws {
        let day = Fix.day([Fix.exercise(Fix.bench), Fix.exercise(curl, order: 1), Fix.exercise(Fix.pecDeck, order: 2)])
        let guessed = Fix.session(Fix.launch(day, nil))
        #expect(guessed.exercises.map(\.barType) == [.olympic, .ez, nil])
        #expect(guessed.exercises.map(\.isBarbell) == [true, true, false])
        let chosen = Fix.session(Fix.launch(day, nil), settings: settings(curl, bar: .women))
        #expect(chosen.exercises.map(\.barType) == [.olympic, .women, nil])
    }

    @Test func platesRoundOnTheBarOfTheExercise() throws {
        let info = try #require(Fix.directory.info(curl))
        var profile = UserProfile(createdAt: .t0, updatedAt: .t0)
        profile.ezBarWeightKg = 8
        #expect(LiveSessionPlanner.rounding(for: info, profile: profile) == .plates(barKg: 8, smallestPlateKg: 1.25))
        let chosen = ExerciseSettings(exercise: curl, barType: .olympic, createdAt: .t0, updatedAt: .t0)
        #expect(LiveSessionPlanner.rounding(for: info, profile: profile, settings: chosen) == .plates(barKg: 20, smallestPlateKg: 1.25))
    }

    @Test func theCalculatorReadsAndRemembersTheBarOfTheExercise() async throws {
        let fixture = ActiveSessionFixture()
        let service = fixture.makeService()
        var profile = UserProfile(createdAt: .t0, updatedAt: .t0)
        profile.ezBarWeightKg = 12
        try await fixture.profiles.save(profile)

        let guessed = try await service.barSetup(for: curl)
        #expect(guessed.bar == .ez && guessed.barKg == 12 && guessed.platesKg == [25, 20, 15, 10, 5, 2.5, 1.25])
        #expect(guessed.barWeightsKg[.trap] == 25)

        try await service.saveBarType(.women, for: curl)
        #expect(try await fixture.settings.settings(for: curl)?.barType == .women)
        #expect(try await service.barSetup(for: curl).bar == .women)

        // Revenir à la barre devinée efface le choix : l'exercice suit de nouveau la détection.
        try await service.saveBarType(.ez, for: curl)
        #expect(try await fixture.settings.settings(for: curl)?.barType == nil)
    }

    /// La barre d'une séance lancée est déjà la barre résolue, choix inclus. La réenregistrer telle quelle (ce que faisait le
    /// calculateur à son ouverture) garde le choix : la barre devinée vient de l'annuaire, pas de la séance.
    @Test func theRememberedBarSurvivesTheNextSession() async throws {
        let fixture = ActiveSessionFixture()
        try await fixture.settings.save(ExerciseSettings(exercise: Fix.bench, barType: .women, createdAt: .t0, updatedAt: .t0))
        let service = fixture.makeService()
        let session = try await service.start(Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil))
        let resolved = try #require(session.exercises.first?.barType)
        #expect(resolved == .women)

        let setup = try await service.barSetup(for: Fix.bench)
        #expect(setup.bar == .women)
        try await service.saveBarType(resolved, for: Fix.bench)
        #expect(try await fixture.settings.settings(for: Fix.bench)?.barType == .women)
        #expect(try await service.barSetup(for: Fix.bench).bar == .women)

        // La barre devinée du développé couché, l'olympique, efface toujours le choix.
        try await service.saveBarType(.olympic, for: Fix.bench)
        #expect(try await fixture.settings.settings(for: Fix.bench)?.barType == nil)
    }

    @Test func thePlatesAreSavedToTheProfile() async throws {
        let fixture = ActiveSessionFixture()
        let service = fixture.makeService()
        try await service.savePlates([5])
        #expect(try await fixture.profiles.load() == nil)
        try await fixture.profiles.save(UserProfile(createdAt: .t0, updatedAt: .t0))
        try await service.savePlates([1.25, 0, 20, 10])
        #expect(try await fixture.profiles.load()?.availablePlatesKg == [20, 10, 1.25])
    }
}
