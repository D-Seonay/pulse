import Foundation

/// Le champ d'une série auquel le clavier est lié : l'exercice, la série et la valeur saisie.
public struct KeypadField: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case weight
        case reps
        case duration
        /// La distance d'une série de cardio, tapée en kilomètres ou en miles.
        case distance
    }

    public var exercise: UUID
    public var set: UUID
    public var kind: Kind

    public init(exercise: UUID, set: UUID, kind: Kind) {
        self.exercise = exercise
        self.set = set
        self.kind = kind
    }
}
