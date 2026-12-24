import Foundation

/// A set of the Hevy export, with the session and the exercise that carry it. An empty field of the export becomes `nil`.
public struct HevyRow: Sendable, Equatable {
    public let title: String
    public let startedAt: Date
    public let endedAt: Date
    public let description: String?
    public let exerciseTitle: String
    public let supersetID: Int?
    public let exerciseNotes: String?
    public let setIndex: Int
    public let setType: String
    public let weightKg: Double?
    public let reps: Int?
    public let distanceKm: Double?
    public let durationSeconds: Int?
    public let rpe: Double?
}
