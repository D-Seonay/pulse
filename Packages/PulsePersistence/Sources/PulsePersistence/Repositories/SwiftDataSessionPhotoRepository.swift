import Foundation
import PulseDomain
import SwiftData

/// Session photos, in the synced store: they follow the session in iCloud.
/// Deletion is soft, like the track's: the CloudKit mirror propagates the mark, without the image or the thumbnail.
@ModelActor
public actor SwiftDataSessionPhotoRepository: SessionPhotoRepository {
    public func photos(for sessionID: UUID) throws -> [SessionPhoto] {
        let rows = try modelContext.fetch(FetchDescriptor<StoredSessionPhoto>(
            predicate: #Predicate { $0.sessionID == sessionID && $0.deletedAt == nil },
            sortBy: [SortDescriptor(\.order), SortDescriptor(\.createdAt)]))
        return rows.map { $0.toDomain() }
    }

    public func image(of photoID: UUID) throws -> PhotoImage? {
        var descriptor = FetchDescriptor<StoredSessionPhoto>(predicate: #Predicate { $0.id == photoID && $0.deletedAt == nil },
                                                             sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        guard let row = try modelContext.fetch(descriptor).first, let image = row.imageData, let thumbnail = row.thumbnailData else {
            return nil
        }
        return PhotoImage(image: image, thumbnail: thumbnail)
    }

    public func add(_ photo: SessionPhoto, image: PhotoImage) throws {
        modelContext.insert(StoredSessionPhoto(photo, image: image))
        try modelContext.saveOrRollback()
    }

    public func delete(photoID: UUID) throws {
        let rows = try modelContext.fetch(FetchDescriptor<StoredSessionPhoto>(
            predicate: #Predicate { $0.id == photoID && $0.deletedAt == nil }))
        guard !rows.isEmpty else { return }
        let now = Date()
        for row in rows {
            row.markDeleted(at: now)
        }
        try modelContext.saveOrRollback()
    }

    public func deleteAll(sessionID: UUID) throws {
        guard try modelContext.markSessionPhotosDeleted(sessionID: sessionID, at: Date()) else { return }
        try modelContext.saveOrRollback()
    }
}

extension ModelContext {
    /// Marks the session's live photos deleted, without saving; true if at least one was.
    /// Only the mark goes to iCloud: the image and the thumbnail are erased.
    @discardableResult
    func markSessionPhotosDeleted(sessionID: UUID, at date: Date) throws -> Bool {
        let rows = try fetch(FetchDescriptor<StoredSessionPhoto>(
            predicate: #Predicate { $0.sessionID == sessionID && $0.deletedAt == nil }))
        for row in rows {
            row.markDeleted(at: date)
        }
        return !rows.isEmpty
    }
}
