import Foundation
import PulseDomain

public enum SessionPhotoError: Error, Equatable {
    /// The session already has `SessionPhoto.maxPerSession` photos.
    case full
    /// The data is not a readable image.
    case unreadable
}

/// A session's photos: image processing, limit of 6 per session and display rank, on top of the repository. An actor: image
/// processing (reading, shrinking, re-encoding) runs on its executor, never on the main actor.
public actor SessionPhotoService {
    private let repository: any SessionPhotoRepository
    private let timeZone: TimeZone
    private let now: @Sendable () -> Date
    /// Additions run one after the other: without it, two concurrent additions would read the same photo count (the actor is
    /// released at each `await`) and exceed the limit or share a rank.
    private let queue = SerialTaskQueue()

    public init(repository: any SessionPhotoRepository, timeZone: TimeZone = .current, now: @escaping @Sendable () -> Date) {
        self.repository = repository
        self.timeZone = timeZone
        self.now = now
    }

    /// The session's photos, in display order.
    public func photos(for sessionID: UUID) async throws -> [SessionPhoto] {
        try await repository.photos(for: sessionID)
    }

    /// The photo's thumbnail (JPEG); `nil` if it does not exist or was deleted.
    public func thumbnail(of photoID: UUID) async throws -> Data? {
        try await repository.image(of: photoID)?.thumbnail
    }

    /// The photo's image (JPEG); `nil` if it does not exist or was deleted.
    public func image(of photoID: UUID) async throws -> Data? {
        try await repository.image(of: photoID)?.image
    }

    /// Processes the image off the main actor, then adds it last (`order` = largest + 1). Refuses a seventh photo with `.full`,
    /// unreadable data with `.unreadable`; a re-encoding failure is passed up as is.
    public func add(_ data: Data, to sessionID: UUID) async throws -> SessionPhoto {
        try await queue.run { try await self.append(data, to: sessionID) }
    }

    private func append(_ data: Data, to sessionID: UUID) async throws -> SessionPhoto {
        let existing = try await repository.photos(for: sessionID)
        guard SessionPhotoRules.remainingSlots(current: existing.count) > 0 else { throw SessionPhotoError.full }
        let processed: ProcessedPhoto
        do {
            processed = try PhotoProcessor.process(data, timeZone: timeZone)
        } catch PhotoProcessingError.unreadable {
            throw SessionPhotoError.unreadable
        }
        let date = now()
        let photo = SessionPhoto(id: UUID(), sessionID: sessionID, order: (existing.map(\.order).max() ?? -1) + 1,
                                 createdAt: date, updatedAt: date)
        try await repository.add(photo, image: processed.image)
        return photo
    }

    /// Deletes the photo; a slot frees up in the session.
    public func delete(photoID: UUID) async throws {
        try await repository.delete(photoID: photoID)
    }

    /// Deletes all the session's photos (soft delete, the image is erased). It goes through the additions queue: an addition
    /// already started finishes first, then it is removed with the others.
    public func deleteAll(sessionID: UUID) async throws {
        try await queue.run { try await self.repository.deleteAll(sessionID: sessionID) }
    }
}
