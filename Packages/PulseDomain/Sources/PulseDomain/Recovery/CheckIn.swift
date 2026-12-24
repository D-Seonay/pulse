import Foundation

/// Answers of the morning check-in, each from 0 to 4, 4 being the best state.
public struct CheckInAnswers: Sendable, Equatable, Codable {
    public var sleep: Int
    public var pain: Int
    public var motivation: Int

    public init(sleep: Int, pain: Int, motivation: Int) {
        self.sleep = sleep
        self.pain = pain
        self.motivation = motivation
    }
}

/// A check-in recorded for a day, with the estimated score it produced.
public struct CheckIn: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var day: Date
    public var answers: CheckInAnswers
    public var score: Double
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), day: Date, answers: CheckInAnswers, score: Double, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.day = day
        self.answers = answers
        self.score = score
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
