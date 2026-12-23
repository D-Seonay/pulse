import Foundation
import PulseDomain
import SwiftData

/// The draft of the run in progress, local only: it carries the heart rates read from Apple Health (M8 boundary).
/// `id` is the session's, a unique key (the local store is not subject to the CloudKit rules).
/// Since V9, the row is only the header: the points and heart rates go, by appending, into `StoredRunDraftChunk`, and
/// each save only rewrites the header and a small chunk. A draft from before (`isChunked` false) keeps everything in
/// `payload` and is read back as is.
@Model
public final class StoredRunDraft {
    @Attribute(.unique) public var id: UUID = UUID()
    /// The `RunDraft` as JSON: whole before V9; without its points or heart rates in the chunked format.
    public var payload: Data?
    public var updatedAt: Date = Date()
    /// True for the chunked format (V9).
    public var isChunked: Bool = false
    /// The points and heart rates already written in the chunks.
    public var storedPointCount: Int = 0
    public var storedHeartRateCount: Int = 0
    /// The timestamp of the last written point: a track that no longer extends it is rewritten in full.
    public var lastPointAt: Date?
    /// The next chunk number.
    public var chunkCount: Int = 0

    public init(id: UUID) {
        self.id = id
    }

    /// Rewrites the header: the draft without its points or heart rates.
    func writeHeader(_ draft: RunDraft) throws {
        var header = draft
        header.points = []
        header.heartRates = []
        payload = try JSONEncoder().encode(header)
        updatedAt = draft.updatedAt
        isChunked = true
    }

    /// The header (chunked format) or the whole draft (format from before V9); `nil` if it can no longer be read.
    func decodedPayload() -> RunDraft? {
        payload.flatMap { data in logger.attempt("Brouillon de course illisible") { try JSONDecoder().decode(RunDraft.self, from: data) } }
    }
}

/// A chunk of points and heart rates added to draft `draftID` by a save: never rewritten, read back in `order`.
@Model
public final class StoredRunDraftChunk {
    public var draftID: UUID = UUID()
    public var order: Int = 0
    public var points: Data?
    public var heartRates: Data?

    init(draftID: UUID, order: Int, points: ArraySlice<RunTrackPoint>, heartRates: ArraySlice<Double>) throws {
        self.draftID = draftID
        self.order = order
        self.points = points.isEmpty ? nil : try JSONEncoder().encode(Array(points))
        self.heartRates = heartRates.isEmpty ? nil : try JSONEncoder().encode(Array(heartRates))
    }

    func decodedPoints() throws -> [RunTrackPoint] {
        try points.map { try JSONDecoder().decode([RunTrackPoint].self, from: $0) } ?? []
    }

    func decodedHeartRates() throws -> [Double] {
        try heartRates.map { try JSONDecoder().decode([Double].self, from: $0) } ?? []
    }
}
