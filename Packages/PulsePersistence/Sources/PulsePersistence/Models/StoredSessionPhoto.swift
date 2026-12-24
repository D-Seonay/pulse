import Foundation
import PulseDomain
import SwiftData

/// A session photo, synced with iCloud: the image (JPEG, long side 2,048 px) and its thumbnail (400 px).
/// Everything is optional or has a default value and nothing is unique, as CloudKit requires.
/// The two images, being large, are stored outside the database (`externalStorage`).
@Model
public final class StoredSessionPhoto {
    public var id: UUID = UUID()
    public var sessionID: UUID?
    public var order: Int = 0
    @Attribute(.externalStorage) public var imageData: Data?
    @Attribute(.externalStorage) public var thumbnailData: Data?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ photo: SessionPhoto, image: PhotoImage) {
        id = photo.id
        sessionID = photo.sessionID
        order = photo.order
        imageData = image.image
        thumbnailData = image.thumbnail
        createdAt = photo.createdAt
        updatedAt = photo.updatedAt
    }

    /// Soft deletion: keeps only the mark, never the image or the thumbnail.
    public func markDeleted(at date: Date) {
        imageData = nil
        thumbnailData = nil
        deletedAt = date
        updatedAt = date
    }

    public func toDomain() -> SessionPhoto {
        SessionPhoto(id: id, sessionID: sessionID ?? UUID(), order: order, createdAt: createdAt, updatedAt: updatedAt)
    }
}
