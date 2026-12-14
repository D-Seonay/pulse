import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

private let bench = ExerciseReference.content(id: "bench-press-barbell")

/// L'étoile de la fiche bascule dès l'appui, avant la fin de l'écriture, comme celle de la bibliothèque.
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

/// Deux appuis rapides : le second voit l'étoile allumée par le premier, l'éteint, et l'état enregistré suit le dernier appui
/// même si la première écriture finit après.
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

/// Une écriture refusée rallume l'étoile comme avant, une fois l'échec connu, et le dit.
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

/// Des réglages d'exercice en mémoire dont la prochaine écriture peut attendre `releaseGate()` avant d'écrire, ou être refusée.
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

    /// Attend qu'une écriture soit suspendue ; faux après cinq secondes, pour qu'une régression échoue au lieu de bloquer.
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
