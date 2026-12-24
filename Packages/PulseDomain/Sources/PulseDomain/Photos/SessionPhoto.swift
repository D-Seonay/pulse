import Foundation

/// The metadata of a session photo; the image lives apart (`PhotoImage`).
public struct SessionPhoto: Sendable, Equatable, Identifiable, Codable {
    public var id: UUID
    public var sessionID: UUID
    /// Display rank in the session, starting at 0.
    public var order: Int
    public var createdAt: Date
    public var updatedAt: Date

    /// Maximum number of photos per session.
    public static let maxPerSession = 6

    public init(id: UUID, sessionID: UUID, order: Int, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.sessionID = sessionID
        self.order = order
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// An image and its thumbnail, both in JPEG.
public struct PhotoImage: Sendable, Equatable {
    /// Long side of 2 048 px, about 600 KB.
    public var image: Data
    /// Long side of 400 px.
    public var thumbnail: Data

    public init(image: Data, thumbnail: Data) {
        self.image = image
        self.thumbnail = thumbnail
    }
}
