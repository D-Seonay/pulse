import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

/// A favorite goes ahead of the recent ones, is kept in the exercise settings without touching the others, and is read back.
@MainActor @Test func aFavoriteComesFirstAndIsStoredWithTheOtherSettings() async throws {
    let fixture = TrainFixture()
    try await fixture.log(.content(id: "plank"), on: TrainClock.date(day: 1, hour: 18), sets: [LoggedSet(weightKg: 0, reps: 1)])
    let curl = ExerciseReference.content(id: "barbell-curl")
    let existing = ExerciseSettings(exercise: curl, incrementKg: 1.25, createdAt: fixture.now, updatedAt: fixture.now)
    try await fixture.environment.exerciseSettings.save(existing)
    let model = LibraryModel(environment: fixture.environment, mode: .browse)
    await model.load()
    #expect(model.results.first?.reference == .content(id: "plank"))
    #expect(!model.isFavorite(curl))

    await model.toggleFavorite(curl)
    #expect(model.isFavorite(curl))
    #expect(model.results.prefix(2).map(\.reference) == [curl, .content(id: "plank")])
    let stored = try #require(try await fixture.environment.exerciseSettings.settings(for: curl))
    #expect(stored.isFavorite && stored.incrementKg == 1.25 && stored.id == existing.id)

    let reopened = LibraryModel(environment: fixture.environment, mode: .pick(multiple: true))
    await reopened.load()
    #expect(reopened.isFavorite(curl) && reopened.results.first?.reference == curl)

    await model.toggleFavorite(curl)
    #expect(!model.isFavorite(curl))
    #expect(try await fixture.environment.exerciseSettings.settings(for: curl)?.isFavorite == false)
    await reopened.reloadFavorites()
    #expect(!reopened.isFavorite(curl))
}

/// A refused write puts the star back as before and says so.
@MainActor @Test func aFavoriteThatCannotBeSavedIsUndone() async {
    let fixture = TrainFixture(exerciseSettings: UnwritableSettingsRepository())
    let model = LibraryModel(environment: fixture.environment, mode: .browse)
    await model.load()
    await model.toggleFavorite(.content(id: "plank"))
    #expect(!model.isFavorite(.content(id: "plank")))
    #expect(model.errorMessage != nil)
}

/// The star of the detail screen writes the same setting as the library.
@MainActor @Test func theSheetStarTogglesTheFavorite() async throws {
    let fixture = TrainFixture()
    let bench = ExerciseReference.content(id: "bench-press-barbell")
    try await fixture.environment.exerciseSettings.save(
        ExerciseSettings(exercise: bench, warmupSetCount: 2, createdAt: fixture.now, updatedAt: fixture.now))
    let sheet = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await sheet.load()
    #expect(!sheet.isFavorite)
    await sheet.toggleFavorite()
    #expect(sheet.isFavorite)
    let stored = try #require(try await fixture.environment.exerciseSettings.settings(for: bench))
    #expect(stored.isFavorite && stored.warmupSetCount == 2)

    let library = LibraryModel(environment: fixture.environment, mode: .browse)
    await library.load()
    #expect(library.isFavorite(bench))
}

private struct UnwritableSettingsRepository: ExerciseSettingsRepository {
    struct Refused: Error {}

    func all() async throws -> [ExerciseSettings] { [] }
    func settings(for exercise: ExerciseReference) async throws -> ExerciseSettings? { nil }
    func save(_ settings: ExerciseSettings) async throws { throw Refused() }
}
