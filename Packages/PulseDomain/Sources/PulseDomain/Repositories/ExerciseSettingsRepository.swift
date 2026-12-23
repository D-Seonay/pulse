import Foundation

public protocol ExerciseSettingsRepository: Sendable {
    func all() async throws -> [ExerciseSettings]
    /// The settings of an exercise; the most recent by `updatedAt` if there are several (iCloud restore).
    func settings(for exercise: ExerciseReference) async throws -> ExerciseSettings?
    /// Replaces the active record of the same exercise: it is updated and keeps its `id`.
    func save(_ settings: ExerciseSettings) async throws
}
