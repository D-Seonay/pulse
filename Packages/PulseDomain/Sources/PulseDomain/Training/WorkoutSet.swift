import Foundation

public enum SetType: String, Sendable, Codable, CaseIterable {
    case warmup
    case working
    case drop
    case failure
}

public enum ReplacementReason: String, Sendable, Codable, CaseIterable {
    case machineBusy
    case pain
    case other
}

/// A set of a session (spec M2 §5.3). A « ratée » set is read from `isMissed`, with no dedicated field.
public struct WorkoutSet: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var order: Int
    public var exercise: ExerciseReference
    public var exerciseName: String
    public var setType: SetType
    public var supersetGroup: Int?
    public var plannedWeightKg: Double?
    public var plannedReps: Int?
    public var actualWeightKg: Double?
    public var actualReps: Int?
    public var durationSeconds: Int?
    /// The distance of a cardio set, in meters; `nil` for other sets.
    public var distanceMeters: Double?
    public var rpe: Double?
    public var restSeconds: Int?
    public var completedAt: Date?
    public var isPersonalRecord: Bool
    public var replacedExercise: ExerciseReference?
    public var replacementReason: ReplacementReason?

    public init(id: UUID = UUID(), order: Int, exercise: ExerciseReference, exerciseName: String, setType: SetType,
                supersetGroup: Int? = nil, plannedWeightKg: Double? = nil, plannedReps: Int? = nil,
                actualWeightKg: Double? = nil, actualReps: Int? = nil, durationSeconds: Int? = nil,
                distanceMeters: Double? = nil, rpe: Double? = nil,
                restSeconds: Int? = nil, completedAt: Date? = nil, isPersonalRecord: Bool = false,
                replacedExercise: ExerciseReference? = nil, replacementReason: ReplacementReason? = nil) {
        self.id = id
        self.order = order
        self.exercise = exercise
        self.exerciseName = exerciseName
        self.setType = setType
        self.supersetGroup = supersetGroup
        self.plannedWeightKg = plannedWeightKg
        self.plannedReps = plannedReps
        self.actualWeightKg = actualWeightKg
        self.actualReps = actualReps
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.rpe = rpe
        self.restSeconds = restSeconds
        self.completedAt = completedAt
        self.isPersonalRecord = isPersonalRecord
        self.replacedExercise = replacedExercise
        self.replacementReason = replacementReason
    }

    /// True when fewer reps were done than planned.
    public var isMissed: Bool {
        guard let plannedReps, let actualReps else { return false }
        return actualReps < plannedReps
    }
}
