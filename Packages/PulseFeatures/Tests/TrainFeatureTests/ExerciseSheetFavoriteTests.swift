import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

private let bench = ExerciseReference.content(id: "bench-press-barbell")

/// The star of the detail screen toggles on tap, before the write ends, like the library's.
@MainActor @Test func theSheetStarTogglesBeforeTheWriteEnds() async throws {
    let repository = GatedExerciseSettingsRepository()
    let fixture = TrainFixture(exerciseSettings: repository)
    let sheet = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await sheet.load()
    await repository.armGate()
    let tap = Task { await sheet.toggleFavorite() }
    #expect(await repository.waitUntilSuspended())
    #expect(sheet.isFavorite)
    await repository.releaseGate()
    await tap.value
    #expect(sheet.isFavorite)
    #expect(try await repository.settings(for: bench)?.isFavorite == true)
}

/// Two quick taps: the second sees the star lit by the first, turns it off, and the stored state follows the last tap
/// even if the first write finishes after.
@MainActor @Test func twoQuickTapsOnTheSheetStarEndUnstarred() async throws {
    let repository = GatedExerciseSettingsRepository()
    let fixture = TrainFixture(exerciseSettings: repository)
    let sheet = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await sheet.load()
    await repository.armGate()
    let first = Task { await sheet.toggleFavorite() }
    #expect(await repository.waitUntilSuspended())
    await sheet.toggleFavorite()
    #expect(!sheet.isFavorite)
    await repository.releaseGate()
    await first.value
    #expect(!sheet.isFavorite)
    #expect(try await repository.settings(for: bench)?.isFavorite == false)
    #expect(sheet.errorMessage == nil)
}

/// A refused write lights the star again as before, once the failure is known, and says so.
@MainActor @Test func aSheetFavoriteThatCannotBeSavedIsUndone() async throws {
    let repository = GatedExerciseSettingsRepository(refusesSaves: true)
    let fixture = TrainFixture(exerciseSettings: repository)
    let sheet = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await sheet.load()
    await repository.armGate()
    let tap = Task { await sheet.toggleFavorite() }
    #expect(await repository.waitUntilSuspended())
    #expect(sheet.isFavorite)
    await repository.releaseGate()
    await tap.value
    #expect(!sheet.isFavorite)
    #expect(sheet.errorMessage != nil)
    #expect(try await repository.settings(for: bench) == nil)
}

/// In-memory exercise settings whose next write can wait for `releaseGate()` before writing, or be refused.
private actor GatedExerciseSettingsRepository: ExerciseSettingsRepository {
    struct Refused: Error {}

    private let base = InMemoryExerciseSettingsRepository()
    private let refusesSaves: Bool
    private var gateArmed = false
    private var gate: CheckedContinuation<Void, Never>?

    init(refusesSaves: Bool = false) {
        self.refusesSaves = refusesSaves
    }

    func armGate() { gateArmed = true }

    func releaseGate() {
        gate?.resume()
        gate = nil
    }

    /// Waits for a write to be suspended; false after five seconds, so that a regression fails instead of blocking.
    func waitUntilSuspended() async -> Bool {
        var polls = 0
        while gate == nil {
            polls += 1
            guard polls < 5_000 else { return false }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return true
    }

    func all() async throws -> [ExerciseSettings] {
        try await base.all()
    }

    func settings(for exercise: ExerciseReference) async throws -> ExerciseSettings? {
        try await base.settings(for: exercise)
    }

    func save(_ settings: ExerciseSettings) async throws {
        if gateArmed {
            gateArmed = false
            await withCheckedContinuation { gate = $0 }
        }
        if refusesSaves { throw Refused() }
        try await base.save(settings)
    }
}
