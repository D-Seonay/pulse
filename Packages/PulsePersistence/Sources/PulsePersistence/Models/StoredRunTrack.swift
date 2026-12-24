import Foundation
import PulseDomain
import SwiftData

/// The track of a finished Pulse run, synced with iCloud: simplified points, times per km and elevation gain.
/// `id` is the session's. Everything is optional or has a default value and nothing is unique, as CloudKit requires.
/// The points, being large, are stored outside the database (`externalStorage`).
@Model
public final class StoredRunTrack {
    public var id: UUID = UUID()
    @Attribute(.externalStorage) public var points: Data?
    public var splits: Data?
    public var elevationGainMeters: Double?
    /// The efforts of a guided intervals workout (`[RunIntervalEffort]` as JSON), for their pace; `nil` for a free run (V12).
    public var intervalEfforts: Data?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ track: RunTrack) {
        id = track.id
        createdAt = track.createdAt
        apply(track)
    }

    public func apply(_ track: RunTrack) {
        points = CodableColumn.encode(track.points)
        splits = CodableColumn.encode(track.splits)
        elevationGainMeters = track.elevationGainMeters
        intervalEfforts = track.intervalEfforts.isEmpty ? nil : CodableColumn.encode(track.intervalEfforts)
        updatedAt = track.updatedAt
    }

    /// Soft deletion: keeps only the mark, never the track (location data).
    public func markDeleted(at date: Date) {
        points = nil
        splits = nil
        elevationGainMeters = nil
        intervalEfforts = nil
        deletedAt = date
        updatedAt = date
    }

    public func toDomain() -> RunTrack {
        RunTrack(id: id, points: CodableColumn.decode([RunTrackPoint].self, from: points, default: []),
                 splits: CodableColumn.decode([RunSplit].self, from: splits, default: []),
                 elevationGainMeters: elevationGainMeters,
                 intervalEfforts: CodableColumn.decode([RunIntervalEffort].self, from: intervalEfforts, default: []),
                 createdAt: createdAt, updatedAt: updatedAt)
    }
}
