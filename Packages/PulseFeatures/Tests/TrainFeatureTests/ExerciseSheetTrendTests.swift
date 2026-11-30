import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

private let bench = ExerciseReference.content(id: "bench-press-barbell")

/// Huit lundis de développé couché, du 7 septembre au 26 octobre, de 60 à 77,5 kg × 5 : une progression de débutant.
@MainActor
private func risingFixture() async throws -> TrainFixture {
    let fixture = TrainFixture()
    for week in 0..<8 {
        let date = try #require(TrainClock.calendar.date(byAdding: .day, value: 7 * week,
                                                        to: TrainClock.date(month: 9, day: 7, hour: 18)))
        try await fixture.log(on: date, sets: [LoggedSet(weightKg: 60 + 2.5 * Double(week), reps: 5)])
    }
    return fixture
}

@MainActor @Test func trendIsProjectedTwelveWeeksAhead() async throws {
    let fixture = try await risingFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    guard case .rising(let rate) = model.trendState else {
        Issue.record("Tendance attendue en hausse, obtenue \(model.trendState)")
        return
    }
    #expect(rate > 0)
    #expect(model.projection.count == 13)
    #expect(model.projection.first?.date == fixture.now)
    #expect(model.trendText?.hasPrefix("Rythme actuel : +") == true)
    #expect(model.trendText?.hasSuffix("de 1RM estimé par mois") == true)
    // Sans ancienneté, la projection part de la première séance : la fiche le signale.
    #expect(model.asksTrainingAge)
}

@MainActor @Test func aDeclaredTrainingAgeRemovesTheNudge() async throws {
    let fixture = try await risingFixture()
    var profile = UserProfile(createdAt: fixture.now, updatedAt: fixture.now)
    profile.setTrainingAge(.twoToFiveYears, at: fixture.now)
    try await fixture.profiles.save(profile)
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(!model.asksTrainingAge)
    // Huit semaines à +2,5 kg vues après trois ans et demi : la pente serait énorme, le plafond de 4 % par mois la borne.
    guard case .rising(let rate) = model.trendState, let current = model.projection.first?.value else {
        Issue.record("Tendance attendue en hausse")
        return
    }
    #expect(abs(rate - current * 0.04) < 1e-9)
}

@MainActor @Test func aFewSessionsAreNotEnoughForATrend() async throws {
    let fixture = TrainFixture()
    try await fixture.log(on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [LoggedSet(weightKg: 72.5, reps: 5)])
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.trendState == .notEnoughData)
    #expect(model.projection.isEmpty)
    #expect(!model.asksTrainingAge)
}

@MainActor @Test func aFlatHistoryIsStable() async throws {
    let fixture = TrainFixture()
    for week in 0..<8 {
        let date = try #require(TrainClock.calendar.date(byAdding: .day, value: 7 * week,
                                                        to: TrainClock.date(month: 9, day: 7, hour: 18)))
        try await fixture.log(on: date, sets: [LoggedSet(weightKg: week.isMultiple(of: 2) ? 70 : 67.5, reps: 5)])
    }
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.trendState == .stable)
    #expect(model.trendText == "Stable sur la période")
    #expect(model.projection.isEmpty)
}

@MainActor @Test func longTermGoalGetsAMonthOrMoreThanAYear() async throws {
    let fixture = try await risingFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.longTermGoal == nil && model.goalStatus == nil)

    await model.setLongTermGoal(weightKg: 85, reps: 5)
    #expect(model.longTermGoal == LongTermGoal(weightKg: 85, reps: 5, setAt: fixture.now))
    #expect(try await fixture.environment.exerciseSettings.settings(for: bench)?.longTermGoal?.weightKg == 85)
    guard case .expected = model.goalStatus else {
        Issue.record("Date attendue, obtenu \(String(describing: model.goalStatus))")
        return
    }
    #expect(model.goalStatusText?.hasPrefix("Vers ") == true)

    await model.setLongTermGoal(weightKg: 200, reps: 5)
    #expect(model.goalStatus == .beyondAYear)
    #expect(model.goalStatusText == "Plus d'un an au rythme actuel")

    await model.clearLongTermGoal()
    #expect(model.longTermGoal == nil)
    #expect(try await fixture.environment.exerciseSettings.settings(for: bench)?.longTermGoal == nil)
}

@MainActor @Test func aSetAfterTheGoalMarksItReached() async throws {
    let fixture = try await risingFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    await model.setLongTermGoal(weightKg: 80, reps: 5)
    let done = TrainClock.date(day: 2, hour: 18)
    try await fixture.log(on: done, sets: [LoggedSet(weightKg: 80, reps: 5)])
    await model.load()
    #expect(model.goalStatus == .reached(done))
    #expect(model.goalStatusText == "Atteint le 2 novembre")
}

/// Réenregistrer l'objectif sans le changer garde sa date de fixation : la série qui l'avait atteint garde son 🎯.
@MainActor @Test func savingTheSameGoalKeepsItsDate() async throws {
    let fixture = try await risingFixture()
    let earlier = TrainClock.date(month: 10, day: 1, hour: 9)
    let goal = LongTermGoal(weightKg: 80, reps: 5, setAt: earlier)
    try await fixture.environment.exerciseSettings.save(ExerciseSettings(exercise: bench, longTermGoal: goal,
                                                                         createdAt: earlier, updatedAt: earlier))
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    await model.setLongTermGoal(weightKg: 80, reps: 5)
    #expect(model.longTermGoal == goal)
    #expect(try await fixture.environment.exerciseSettings.settings(for: bench)?.longTermGoal?.setAt == earlier)
    // Une autre charge ou d'autres répétitions font un nouvel objectif, daté de maintenant.
    await model.setLongTermGoal(weightKg: 80, reps: 6)
    #expect(model.longTermGoal == LongTermGoal(weightKg: 80, reps: 6, setAt: fixture.now))
}

@MainActor @Test func aGoalOutsideOneToTwelveRepsIsRefused() async throws {
    let fixture = try await risingFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    await model.setLongTermGoal(weightKg: 100, reps: 15)
    #expect(model.longTermGoal == nil && model.errorMessage != nil)
}

@MainActor @Test func rpeAndProgressionSwitchesKeepTheOtherSettings() async throws {
    let fixture = try await risingFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.rpeEnabled && model.progressionEnabled)
    await model.setIncrement(1.25)
    await model.setRPEEnabled(false)
    await model.setProgressionEnabled(false)
    #expect(!model.rpeEnabled && !model.progressionEnabled)
    let saved = try #require(try await fixture.environment.exerciseSettings.settings(for: bench))
    #expect(saved.incrementKg == 1.25 && !saved.rpeEnabled && !saved.progressionEnabled)
    await model.setRPEEnabled(true)
    #expect(try await fixture.environment.exerciseSettings.settings(for: bench)?.rpeEnabled == true)
}
