import Foundation

/// The pose of a body photo; the order of the cases is the display order: front, side, back.
public enum BodyPose: String, Sendable, Codable, CaseIterable {
    case front
    case side
    case back
}

/// A body photo. It has no SwiftData model and no iCloud copy: only its file, on the iPhone, keeps it.
public struct BodyPhoto: Sendable, Equatable, Identifiable, Codable {
    public var id: UUID
    public var pose: BodyPose
    /// The chosen date: the one from the image metadata, otherwise today, editable.
    public var takenAt: Date
    public var createdAt: Date

    public init(id: UUID, pose: BodyPose, takenAt: Date, createdAt: Date) {
        self.id = id
        self.pose = pose
        self.takenAt = takenAt
        self.createdAt = createdAt
    }
}
