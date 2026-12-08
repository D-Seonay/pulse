import Foundation
import PulseDomain

/// Le favori d'un exercice, écrit dans `ExerciseSettings` : la bibliothèque et la fiche exercice s'en servent.
struct FavoriteStore {
    let settings: any ExerciseSettingsRepository

    /// Met l'exercice en favori ou l'en retire, en gardant ses autres réglages ; rend le réglage enregistré.
    @discardableResult
    func save(_ favorite: Bool, for reference: ExerciseReference, now: Date) async throws -> ExerciseSettings {
        var current = try await settings.settings(for: reference)
            ?? ExerciseSettings(exercise: reference, createdAt: now, updatedAt: now)
        current.isFavorite = favorite
        current.updatedAt = now
        try await settings.save(current)
        return current
    }
}
