import Foundation
@testable import PulseDomain
import Testing

@Test func barTypesHaveTheUsualWeights() {
    #expect(BarType.allCases == [.olympic, .women, .ez, .trap])
    #expect(BarType.allCases.map(\.defaultWeightKg) == [20, 15, 10, 25])
}

@Test func profileKeepsOneWeightPerBar() {
    var profile = UserProfile()
    #expect(BarType.allCases.map(profile.barWeightKg(for:)) == [20, 15, 10, 25])
    profile.setBarWeightKg(12, for: .ez)
    profile.setBarWeightKg(18, for: .olympic)
    #expect(profile.ezBarWeightKg == 12)
    #expect(profile.barWeightKg == 18)
    #expect(profile.barWeightKg(for: .ez) == 12 && profile.barWeightKg(for: .olympic) == 18)
}

@Test func barIsGuessedFromEquipmentThenName() {
    #expect(BarType.guess(equipment: .ezBar, name: "Curl biceps") == .ez)
    #expect(BarType.guess(equipment: .barbell, name: "Curl à la barre EZ") == .ez)
    #expect(BarType.guess(equipment: .barbell, name: "Soulevé de terre à la trap bar") == .trap)
    #expect(BarType.guess(equipment: .barbell, name: "Deadlift barre hexagonale") == .trap)
    #expect(BarType.guess(equipment: .barbell, name: "Hex bar deadlift") == .trap)
    #expect(BarType.guess(equipment: .barbell, name: "Squat arrière") == nil)
    // « ez » in the middle of a word does not count.
    #expect(BarType.guess(equipment: .barbell, name: "Rowing Pendlay Ezra") == nil)
    #expect(BarType.guess(equipment: .dumbbell, name: "Développé couché") == nil)
}

@Test func barTypeOfAnExercisePrefersTheRememberedChoice() {
    #expect(BarType.resolved(chosen: .women, equipment: .ezBar, name: "Curl EZ") == .women)
    #expect(BarType.resolved(chosen: nil, equipment: .ezBar, name: "Curl") == .ez)
    #expect(BarType.resolved(chosen: nil, equipment: .barbell, name: "Squat") == .olympic)
}

@Test func onlyBarExercisesUsePlates() {
    #expect(BarType.usesBar(equipment: .barbell, name: "Squat"))
    #expect(BarType.usesBar(equipment: .ezBar, name: "Curl"))
    #expect(BarType.usesBar(equipment: .machine, name: "Trap bar deadlift"))
    #expect(!BarType.usesBar(equipment: .dumbbell, name: "Curl"))
    #expect(!BarType.usesBar(equipment: .smithMachine, name: "Squat"))
}

@Test func trainingAgeMapsToAFlatDuration() {
    #expect(TrainingAge.allCases == [.starting, .underSixMonths, .sixToTwelveMonths, .oneToTwoYears, .twoToFiveYears,
                                     .overFiveYears])
    #expect(TrainingAge.allCases.map(\.months) == [0, 3, 9, 18, 42, 72])
}

@Test func newProfileHasNoTrainingAge() {
    let profile = UserProfile()
    #expect(profile.trainingAge == nil && profile.trainingAgeSetAt == nil)
}

@Test func settingTheTrainingAgeStampsItsDate() {
    var profile = UserProfile()
    let day = Date(timeIntervalSince1970: 1_800_000_000)
    profile.setTrainingAge(.oneToTwoYears, at: day)
    #expect(profile.trainingAge == .oneToTwoYears && profile.trainingAgeSetAt == day)
    profile.setTrainingAge(nil, at: day.addingTimeInterval(60))
    #expect(profile.trainingAge == nil && profile.trainingAgeSetAt == nil)
}

/// A single question, experience: the strength level is derived from it. Under a year → beginner, 1 to 2 years →
/// intermediate, 2 years and more → advanced (2 to 5 years count as a flat 42 months, beyond 3 years).
@Test func trainingAgeGivesTheStrengthLevel() {
    #expect(TrainingAge.allCases.map(\.strengthLevel)
            == [.beginner, .beginner, .beginner, .intermediate, .advanced, .advanced])
}

@Test func settingTheTrainingAgeSetsTheStrengthLevel() {
    var profile = UserProfile(strengthLevel: .intermediate)
    let day = Date(timeIntervalSince1970: 1_800_000_000)
    profile.setTrainingAge(.overFiveYears, at: day)
    #expect(profile.strengthLevel == .advanced)
    profile.setTrainingAge(.underSixMonths, at: day)
    #expect(profile.strengthLevel == .beginner)
    // Clearing the experience keeps the level: a profile without experience keeps the one it had.
    profile.setTrainingAge(nil, at: day)
    #expect(profile.strengthLevel == .beginner)
    var existing = UserProfile(strengthLevel: .advanced)
    existing.setTrainingAge(nil, at: day)
    #expect(existing.strengthLevel == .advanced && existing.trainingAge == nil)
}

@Test func exerciseSettingsDefaultToRPEAndProgressionOn() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let settings = ExerciseSettings(exercise: .content(id: "back-squat"), createdAt: now, updatedAt: now)
    #expect(settings.rpeEnabled && settings.progressionEnabled)
    #expect(settings.barType == nil && settings.longTermGoal == nil)

    let full = ExerciseSettings(exercise: .content(id: "ez-bar-curl"), barType: .women, rpeEnabled: false,
                                progressionEnabled: false,
                                longTermGoal: LongTermGoal(weightKg: 100, reps: 5, setAt: now), createdAt: now, updatedAt: now)
    let decoded = try JSONDecoder().decode(ExerciseSettings.self, from: JSONEncoder().encode(full))
    #expect(decoded == full)
}

/// A favorite survives a round trip; an export from before favorites, without `isFavorite`, reads back without a favorite.
@Test func exerciseSettingsDecodeWithoutTheFavorite() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let favorite = ExerciseSettings(exercise: .content(id: "back-squat"), isFavorite: true, createdAt: now, updatedAt: now)
    #expect(try JSONDecoder().decode(ExerciseSettings.self, from: JSONEncoder().encode(favorite)) == favorite)

    var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(favorite)) as? [String: Any])
    object["isFavorite"] = nil
    let old = try JSONDecoder().decode(ExerciseSettings.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(!old.isFavorite && old.exercise == .content(id: "back-squat") && old.rpeEnabled)
    #expect([favorite].favoriteExercises == [.content(id: "back-squat")] && [old].favoriteExercises.isEmpty)
}

@Test func longTermGoalKeepsRepsBetweenOneAndTwelve() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(LongTermGoal(weightKg: 100, reps: 5, setAt: now).isValid)
    #expect(!LongTermGoal(weightKg: 100, reps: 0, setAt: now).isValid)
    #expect(!LongTermGoal(weightKg: 100, reps: 13, setAt: now).isValid)
    #expect(!LongTermGoal(weightKg: 0, reps: 5, setAt: now).isValid)
}

/// « Atteint » follows the « à au moins N reps » rule: load at least the target and reps at least the target, on a normal or
/// to-failure working set. Warm-up and drop sets do not count.
@Test func longTermGoalIsReachedAtLeastAtItsLoadAndReps() {
    let goal = LongTermGoal(weightKg: 100, reps: 5, setAt: Date(timeIntervalSince1970: 1_800_000_000))
    #expect(goal.isReached(setType: .working, weightKg: 100, reps: 5))
    #expect(goal.isReached(setType: .failure, weightKg: 102.5, reps: 6))
    #expect(!goal.isReached(setType: .working, weightKg: 97.5, reps: 8))
    #expect(!goal.isReached(setType: .working, weightKg: 100, reps: 4))
    #expect(!goal.isReached(setType: .working, weightKg: nil, reps: 5))
    #expect(!goal.isReached(setType: .working, weightKg: 100, reps: nil))
    #expect(!goal.isReached(setType: .warmup, weightKg: 100, reps: 5))
    #expect(!goal.isReached(setType: .drop, weightKg: 100, reps: 5))
}

/// Two settings rows for the same exercise, as after an iCloud restore: the most recent by `updatedAt` wins everywhere,
/// like `ExerciseSettingsRepository.settings(for:)` and the detail screen.
@Test func theLatestSettingsRowWinsForEachExercise() {
    let bench = ExerciseReference.content(id: "bench-press-barbell")
    let pullUp = ExerciseReference.content(id: "pull-up")
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    let newerOff = ExerciseSettings(exercise: bench, rpeEnabled: false, createdAt: date, updatedAt: date.addingTimeInterval(60))
    let olderOn = ExerciseSettings(exercise: bench, rpeEnabled: true, createdAt: date, updatedAt: date)
    let olderOff = ExerciseSettings(exercise: pullUp, rpeEnabled: false, createdAt: date, updatedAt: date)
    let newerOn = ExerciseSettings(exercise: pullUp, rpeEnabled: true, createdAt: date, updatedAt: date.addingTimeInterval(60))
    let rows = [newerOff, olderOn, olderOff, newerOn]
    #expect(rows.latestByExercise == [bench: newerOff, pullUp: newerOn])
    #expect(rows.rpeDisabledExercises == [bench])
}
