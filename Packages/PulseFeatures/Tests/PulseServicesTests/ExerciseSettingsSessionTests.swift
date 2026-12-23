import Foundation
import PulseDomain
@testable import PulseServices
import Testing

/// Per-exercise settings in a session (issue #153): progression and RPE turned off, bar guessed or remembered.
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
        // 60 × 12 on all three sets: the progression would suggest an increase.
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

    /// Deliberate choice: the deload and the recovery still take priority over an exercise setting. With progression off, the
    /// loads of a deload week still drop by 10%, and a lightened session keeps its fewer sets.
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

    /// RPE off: no RPE cap, and no « RPE 7,5 max » in the note of the day, even on a tired day.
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
        // RPE 9.5 last time: the increase waits, unless the RPE of the exercise is turned off.
        let hard = [Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 12), Fix.done(Fix.bench, 60, 12)].map { rated($0, 9.5) }
        let launch = Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil)
        let held = Fix.session(launch, history: [Fix.bench: hard])
        #expect(try #require(held.exercises.first).sets.allSatisfy { !$0.proposed.isIncrease })
        let ignored = Fix.session(launch, history: [Fix.bench: hard], settings: settings(Fix.bench, rpe: false))
        #expect(try #require(ignored.exercises.first).sets.contains { $0.proposed.isIncrease })
    }

    // MARK: - Bar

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

        // Going back to the guessed bar clears the choice: the exercise follows the detection again.
        try await service.saveBarType(.ez, for: curl)
        #expect(try await fixture.settings.settings(for: curl)?.barType == nil)
    }

    /// The bar of a started session is already the resolved bar, choice included. Saving it again as is (what the calculator did
    /// when it opened) keeps the choice: the guessed bar comes from the directory, not from the session.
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

        // The guessed bar of the bench press, the Olympic one, always clears the choice.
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
