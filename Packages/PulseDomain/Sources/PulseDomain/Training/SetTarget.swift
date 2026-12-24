/// Target rep range for a specific set of a routine exercise.
public struct SetTarget: Sendable, Equatable, Codable {
    public var repsMin: Int
    public var repsMax: Int

    public init(repsMin: Int, repsMax: Int) {
        self.repsMin = repsMin
        self.repsMax = repsMax
    }
}
