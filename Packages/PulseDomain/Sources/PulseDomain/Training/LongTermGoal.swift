import Foundation

/// L'objectif à long terme d'un exercice (issue #150) : une performance visée, charge × répétitions, et sa date de fixation.
public struct LongTermGoal: Sendable, Equatable, Codable {
    public static let repsRange = 1...12

    public var weightKg: Double
    public var reps: Int
    /// Le moment où l'objectif a été fixé : seules les séries faites ensuite peuvent l'atteindre.
    public var setAt: Date

    public init(weightKg: Double, reps: Int, setAt: Date) {
        self.weightKg = weightKg
        self.reps = reps
        self.setAt = setAt
    }

    /// Une charge positive et de 1 à 12 répétitions, comme le 1RM estimé.
    public var isValid: Bool {
        weightKg > 0 && Self.repsRange.contains(reps)
    }

    /// Vrai pour une série de travail (normale ou à l'échec) à au moins la charge et les répétitions visées, comme les records
    /// (« à au moins N reps »). Échauffements et séries dégressives ne comptent pas, comme dans la tendance.
    public func isReached(setType: SetType, weightKg: Double?, reps: Int?) -> Bool {
        guard setType == .working || setType == .failure else { return false }
        return (weightKg ?? 0) >= self.weightKg - 1e-9 && (reps ?? 0) >= self.reps
    }
}
