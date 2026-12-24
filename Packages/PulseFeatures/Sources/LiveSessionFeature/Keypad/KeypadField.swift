import Foundation

/// The set field the keypad is bound to: the exercise, the set and the typed value.
public struct KeypadField: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case weight
        case reps
        case duration
        /// The distance of a cardio set, typed in kilometers or miles.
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
