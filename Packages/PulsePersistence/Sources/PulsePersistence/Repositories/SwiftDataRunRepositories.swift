import Foundation
import PulseDomain
import SwiftData

/// The run track, in the synced store. Without a unique key (CloudKit), two devices may each create a row for the same
/// session: reading takes the most recent one and deletion marks them all.
@ModelActor
public actor SwiftDataRunTrackRepository: RunTrackRepository {
    public func track(for sessionID: UUID) throws -> RunTrack? {
        var descriptor = FetchDescriptor<StoredRunTrack>(predicate: #Predicate { $0.id == sessionID && $0.deletedAt == nil },
                                                         sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first?.toDomain()
    }

    /// Updates the session's row, even if marked deleted (it comes back), or creates one.
    public func save(_ track: RunTrack) throws {
        var stamped = track
        stamped.updatedAt = Date()
        let id = track.id
        let rows = try modelContext.fetch(FetchDescriptor<StoredRunTrack>(predicate: #Predicate { $0.id == id },
                                                                          sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
        if let existing = rows.first(where: { $0.deletedAt == nil }) ?? rows.first {
            existing.deletedAt = nil
            existing.apply(stamped)
        } else {
            modelContext.insert(StoredRunTrack(stamped))
        }
        try modelContext.saveOrRollback()
    }

    /// Soft delete, like sessions: the CloudKit mirror propagates the mark, without the coordinates.
    public func delete(sessionID: UUID) throws {
        guard try modelContext.markRunTracksDeleted(sessionID: sessionID, at: Date()) else { return }
        try modelContext.saveOrRollback()
    }
}

extension ModelContext {
    /// Marks the live rows of the session's track deleted, without saving; true if at least one was.
    /// Only the mark goes to iCloud: the coordinates, the per-km times and the elevation are cleared.
    @discardableResult
    func markRunTracksDeleted(sessionID: UUID, at date: Date) throws -> Bool {
        let rows = try fetch(FetchDescriptor<StoredRunTrack>(predicate: #Predicate { $0.id == sessionID && $0.deletedAt == nil }))
        for row in rows {
            row.markDeleted(at: date)
        }
        return !rows.isEmpty
    }
}
