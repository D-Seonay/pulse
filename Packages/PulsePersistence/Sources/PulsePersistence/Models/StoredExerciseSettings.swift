import Foundation
import PulseDomain
import SwiftData

@Model
public final class StoredExerciseSettings {
    public var id: UUID = UUID()
    public var contentExerciseID: String?
    public var userExerciseID: UUID?
    public var incrementKg: Double?
    public var warmupSetCount: Int?
    public var barType: String?
    public var rpeEnabled: Bool = true
    public var progressionEnabled: Bool = true
    public var goalWeightKg: Double?
    public var goalReps: Int?
    public var goalSetAt: Date?
    /// L'exercice est en favori : la bibliothèque le montre en tête (V19).
    public var isFavorite: Bool = false
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ settings: ExerciseSettings) {
        id = settings.id
        createdAt = settings.createdAt
        apply(settings)
    }

    public func apply(_ settings: ExerciseSettings) {
        contentExerciseID = settings.exercise.contentID
        userExerciseID = settings.exercise.userID
        incrementKg = settings.incrementKg
        warmupSetCount = settings.warmupSetCount
        barType = settings.barType?.rawValue
        rpeEnabled = settings.rpeEnabled
        progressionEnabled = settings.progressionEnabled
        goalWeightKg = settings.longTermGoal?.weightKg
        goalReps = settings.longTermGoal?.reps
        goalSetAt = settings.longTermGoal?.setAt
        isFavorite = settings.isFavorite
        updatedAt = settings.updatedAt
    }

    public func toDomain() -> ExerciseSettings {
        ExerciseSettings(id: id, exercise: ExerciseReference(contentID: contentExerciseID, userID: userExerciseID) ?? .content(id: ""),
                         incrementKg: incrementKg, warmupSetCount: warmupSetCount, barType: barType.flatMap(BarType.init(rawValue:)),
                         rpeEnabled: rpeEnabled, progressionEnabled: progressionEnabled, longTermGoal: longTermGoal,
                         isFavorite: isFavorite, createdAt: createdAt, updatedAt: updatedAt)
    }

    /// L'objectif à long terme, s'il a ses trois champs (un appareil plus ancien les ignore).
    private var longTermGoal: LongTermGoal? {
        guard let goalWeightKg, let goalReps, let goalSetAt else { return nil }
        return LongTermGoal(weightKg: goalWeightKg, reps: goalReps, setAt: goalSetAt)
    }
}
