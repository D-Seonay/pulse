import Foundation
import PulseDomain

/// Exercise settings as `all()` returns them, duplicates included (two rows for the same exercise after an iCloud
/// restore); `all()` can also fail. Shared by the stats and history test targets.
public struct ListedExerciseSettingsRepository: ExerciseSettingsRepository {
    public struct Unreadable: Error {}

    public let rows: [ExerciseSettings]
    public let isFailing: Bool

    public init(rows: [ExerciseSettings] = [], isFailing: Bool = false) {
        self.rows = rows
        self.isFailing = isFailing
    }

    public func all() async throws -> [ExerciseSettings] {
        if isFailing { throw Unreadable() }
        return rows
    }

    public func settings(for exercise: ExerciseReference) async throws -> ExerciseSettings? {
        if isFailing { throw Unreadable() }
        return rows.latestByExercise[exercise]
    }

    public func save(_ settings: ExerciseSettings) async throws {}
}
