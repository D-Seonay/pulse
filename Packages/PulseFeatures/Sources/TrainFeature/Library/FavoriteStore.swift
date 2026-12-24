import Foundation
import PulseDomain

/// The favorite flag of an exercise, written in `ExerciseSettings`: the library and the exercise detail screen use it.
struct FavoriteStore {
    let settings: any ExerciseSettingsRepository

    /// Marks the exercise as a favorite or removes it, keeping its other settings; returns the saved setting.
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
