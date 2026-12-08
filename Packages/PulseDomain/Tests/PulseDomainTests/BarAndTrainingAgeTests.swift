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
    // « ez » au milieu d'un mot ne compte pas.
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

/// Une seule question, l'ancienneté : le niveau en musculation s'en déduit. Moins d'un an → débutant, 1 à 2 ans →
/// intermédiaire, 2 ans et plus → confirmé (les 2 à 5 ans comptent 42 mois forfaitaires, au-delà de 3 ans).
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
    // Effacer l'ancienneté garde le niveau : un profil sans ancienneté garde celui qu'il avait.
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

/// Un favori se garde à l'aller-retour ; un export d'avant les favoris, sans `isFavorite`, se relit sans favori.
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

/// « Atteint » suit la règle « à au moins N reps » : charge au moins visée et répétitions au moins visées, sur une série de
/// travail normale ou à l'échec. Échauffement et dégressive ne comptent pas.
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

/// Deux lignes de réglages pour un même exercice, comme après une restauration iCloud : la plus récente par `updatedAt`
/// l'emporte partout, comme `ExerciseSettingsRepository.settings(for:)` et la fiche.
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
