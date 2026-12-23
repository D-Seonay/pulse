import Foundation
import PulseDomain
import SwiftData

/// Pain reported during the year (#245). A deletion marks the row (`deletedAt`), like the other synced models. Two devices
/// editing the same episode offline: the last one saved wins (CloudKit).
@ModelActor
public actor SwiftDataPainEpisodeRepository: PainEpisodeRepository {
    public func episodes() throws -> [PainEpisode] {
        try modelContext.fetch(FetchDescriptor<StoredPainEpisode>(
            predicate: #Predicate { $0.deletedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)]))
            .compactMap { $0.toDomain() }
    }

    public func save(_ episode: PainEpisode) throws {
        var stamped = episode
        stamped.updatedAt = Date()
        let id = episode.id
        if let existing = try modelContext.first(StoredPainEpisode.self, where: #Predicate { $0.id == id && $0.deletedAt == nil }) {
            existing.apply(stamped)
        } else {
            modelContext.insert(StoredPainEpisode(stamped))
        }
        try modelContext.saveOrRollback()
    }

    public func delete(id: UUID) throws {
        let rows = try modelContext.fetch(FetchDescriptor<StoredPainEpisode>(predicate: #Predicate { $0.id == id && $0.deletedAt == nil }))
        guard !rows.isEmpty else { return }
        let now = Date()
        for row in rows {
            row.deletedAt = now
            row.updatedAt = now
        }
        try modelContext.saveOrRollback()
    }
}
