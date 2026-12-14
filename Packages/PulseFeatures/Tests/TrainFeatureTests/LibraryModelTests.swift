import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

@MainActor @Test func libraryFiltersAndPicksInTapOrder() async {
    let fixture = TrainFixture()
    let model = LibraryModel(environment: fixture.environment, mode: .pick(multiple: true))
    await model.load()
    model.query = "ecarte"
    #expect(!model.results.isEmpty)
    #expect(model.results.allSatisfy { SearchText.fold($0.name).contains("ecarte") })
    #expect(model.results.map(\.reference).contains(.content(id: "pec-deck-machine")))
    model.toggle(.content(id: "pec-deck-machine"))
    model.toggle(.content(id: "cable-crossover"))
    #expect(model.confirm() == [.content(id: "pec-deck-machine"), .content(id: "cable-crossover")])
    #expect(model.selection == [.content(id: "pec-deck-machine"), .content(id: "cable-crossover")])
}

@MainActor @Test func libraryFiltersByGroupAndEquipment() async {
    let model = LibraryModel(environment: TrainFixture().environment, mode: .browse)
    await model.load()
    #expect(model.results.count == ContentLibrary.bundled.activeExercises.count)
    model.filter.group = .chest
    model.filter.equipment = [.dumbbell]
    #expect(!model.results.isEmpty)
    #expect(model.results.allSatisfy { $0.primaryMuscles.contains(.chest) && $0.equipment == .dumbbell })
    model.query = "zzz introuvable"
    #expect(model.results.isEmpty)
    #expect(model.isSearching)
    model.clearFilters()
    #expect(model.filter.isEmpty)
    model.query = "ecarte poulie"
    #expect(model.results.first?.reference == .content(id: "cable-crossover")
        || model.results.first?.reference == .content(id: "low-to-high-cable-fly"))
}

@MainActor @Test func libraryListsRecentExercisesFirst() async throws {
    let fixture = TrainFixture()
    try await fixture.log(.content(id: "plank"), on: TrainClock.date(day: 1, hour: 18), sets: [LoggedSet(weightKg: 0, reps: 1)])
    try await fixture.log(.content(id: "barbell-curl"), on: TrainClock.date(month: 9, day: 1, hour: 18),
                          sets: [LoggedSet(weightKg: 30, reps: 10)])
    let model = LibraryModel(environment: fixture.environment, mode: .browse)
    await model.load()
    #expect(model.results.first?.reference == .content(id: "plank"))
    #expect(model.isRecent(.content(id: "plank")))
    #expect(!model.isRecent(.content(id: "barbell-curl")))
}

@MainActor @Test func libraryOffersUserExercisesButNotArchivedOnes() async throws {
    let fixture = TrainFixture()
    let kept = userExercise(name: "Zercher squat")
    let archived = userExercise(name: "Rowing archivé", isArchived: true)
    try await fixture.store(kept)
    try await fixture.store(archived)
    let model = LibraryModel(environment: fixture.environment, mode: .browse)
    await model.load()
    #expect(model.results.map(\.reference).contains(.user(id: kept.id)))
    #expect(!model.results.map(\.reference).contains(.user(id: archived.id)))
}

@MainActor @Test func libraryShowsTheCurrentEstimatedOneRepMax() async throws {
    let fixture = TrainFixture()
    try await fixture.log(on: TrainClock.date(month: 10, day: 12, hour: 18), sets: [LoggedSet(weightKg: 70, reps: 5)])
    try await fixture.log(on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [LoggedSet(weightKg: 72.5, reps: 5)])
    _ = try await fixture.environment.records.recomputeAll()
    let model = LibraryModel(environment: fixture.environment, mode: .browse)
    await model.load()
    #expect(model.oneRepMax(for: .content(id: "bench-press-barbell")).map { ($0 * 100).rounded() / 100 } == 81.56)
    #expect(model.oneRepMax(for: .content(id: "plank")) == nil)
}

@MainActor @Test func libraryPickModesDecideWhatATouchDoes() async {
    let fixture = TrainFixture()
    let bench = ExerciseReference.content(id: "bench-press-barbell")
    let plank = ExerciseReference.content(id: "plank")

    let browse = LibraryModel(environment: fixture.environment, mode: .browse)
    browse.toggle(bench)
    #expect(browse.confirm().isEmpty)

    let multiple = LibraryModel(environment: fixture.environment, mode: .pick(multiple: true))
    multiple.toggle(bench)
    multiple.toggle(plank)
    multiple.toggle(bench)
    #expect(multiple.confirm() == [plank])

    let single = LibraryModel(environment: fixture.environment, mode: .pick(multiple: false))
    single.toggle(bench)
    single.toggle(plank)
    #expect(single.confirm() == [plank])
}

/// Un exercice perso de poussée, prêt à enregistrer.
@MainActor @Test func aCreatedExerciseIsPickedInPickModes() async throws {
    let fixture = TrainFixture()
    let created = userExercise(name: "Squat landmine")
    try await fixture.store(created)
    let reference = ExerciseReference.user(id: created.id)

    let multiple = LibraryModel(environment: fixture.environment, mode: .pick(multiple: true))
    multiple.toggle(.content(id: "plank"))
    #expect(await multiple.didCreate(created) == false)
    #expect(multiple.confirm() == [.content(id: "plank"), reference])
    #expect(multiple.results.map(\.reference).contains(reference))
    // Déjà choisi, il le reste.
    _ = await multiple.didCreate(created)
    #expect(multiple.confirm() == [.content(id: "plank"), reference])

    let single = LibraryModel(environment: fixture.environment, mode: .pick(multiple: false))
    #expect(await single.didCreate(created))
    #expect(single.confirm() == [reference])

    let browse = LibraryModel(environment: fixture.environment, mode: .browse)
    #expect(await browse.didCreate(created) == false)
    #expect(browse.confirm().isEmpty)
}

@MainActor @Test func theCreatorStartsFromTheSearchedName() {
    let model = LibraryModel(environment: TrainFixture().environment, mode: .browse)
    #expect(model.creator(name: " Rowing landmine ").name == "Rowing landmine")
    #expect(model.creator().name.isEmpty)
}

func userExercise(name: String, isArchived: Bool = false) -> UserExercise {
    let date = TrainClock.date(day: 1, hour: 9)
    return UserExercise(name: name, primaryMuscle: .quads, secondaryMuscles: [.glutes], equipment: .barbell, pattern: .squat,
                        region: .lower, isUnilateral: false, defaultIncrementKg: 5, defaultRestSeconds: 120,
                        isCompound: true, isArchived: isArchived, createdAt: date, updatedAt: date)
}

@Test func eachMovementHasItsOwnSymbol() {
    let symbols = MovementPattern.allCases.map(\.symbolName)
    #expect(Set(symbols).count == MovementPattern.allCases.count)
}

@MainActor @Test func muscleDetailListsTargetingExercisesMainMuscleFirst() async {
    let model = MuscleDetailModel(environment: TrainFixture().environment, muscle: .glutes)
    await model.load()
    #expect(model.primaryExercises.first?.primaryMuscles.first == .glutes)
    #expect(model.primaryExercises.allSatisfy { $0.primaryMuscles.contains(.glutes) })
    #expect(model.secondaryExercises.allSatisfy { $0.secondaryMuscles.contains(.glutes) && !$0.primaryMuscles.contains(.glutes) })
    #expect(model.weeklySets == 0)
    #expect(!model.guide.tips.fr.isEmpty)
}

@Test func muscleWeekTextsFollowFrenchGrammar() {
    #expect(MuscleDetailView.setsText(1.5).hasSuffix("série") || MuscleDetailView.setsText(1.5).hasSuffix("set"))
    #expect(MuscleDetailView.weekComment(0).contains("7"))
}

/// La recherche n'est calculée qu'une fois par changement de texte, de filtre ou d'exercices : la liste, la feuille de filtres et
/// le compte sans filtres relisent le même résultat au lieu de la relancer à chaque rendu.
@MainActor @Test func theSearchRunsOncePerChange() async {
    let model = LibraryModel(environment: TrainFixture().environment, mode: .browse)
    await model.load()
    let start = model.searchCount
    _ = (model.outcome, model.results, model.results.count, model.countWithoutFilters)
    #expect(model.searchCount == start + 1)

    model.query = "ecarte"
    _ = (model.outcome, model.results.isEmpty, model.results.count)
    #expect(model.searchCount == start + 2)
    model.query = "ecarte"
    _ = model.results
    #expect(model.searchCount == start + 2)

    model.filter.equipment = [.kettlebell]
    _ = (model.outcome, model.results.isEmpty, model.results.count, model.countWithoutFilters, model.countWithoutFilters)
    #expect(model.results.isEmpty && model.countWithoutFilters > 0)
    #expect(model.searchCount == start + 4)

    await model.toggleFavorite(.content(id: "plank"))
    _ = (model.results, model.results)
    #expect(model.searchCount == start + 5)
}

@MainActor @Test func aPickerHidesTheExcludedExercises() async {
    let excluded: Set<ExerciseReference> = [.content(id: "pec-deck-machine"), .content(id: "bench-press-barbell")]
    let model = LibraryModel(environment: TrainFixture().environment, mode: .pick(multiple: false), excluding: excluded)
    await model.load()
    #expect(model.results.count == ContentLibrary.bundled.activeExercises.count - excluded.count)
    #expect(!model.results.contains { excluded.contains($0.reference) })
    model.query = "ecarte"
    #expect(!model.results.contains { excluded.contains($0.reference) })
}
