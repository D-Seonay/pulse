import Foundation
import PulseDomain

/// Des réglages d'exercice tels que `all()` les rend, doublons compris (deux lignes pour un même exercice après une
/// restauration iCloud) ; `all()` peut aussi échouer. Partagé par les cibles de test des stats et de l'historique.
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
