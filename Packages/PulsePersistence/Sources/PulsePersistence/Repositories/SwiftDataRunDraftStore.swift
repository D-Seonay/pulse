import Foundation
import PulseDomain
import SwiftData

/// A single, local slot: the draft of the run in progress. A run only appends points and heart rates: each save (every 10 s)
/// rewrites the fixed-size header and appends a chunk of only the new points and heart rates, in a single `save()`. The cost
/// of a save no longer grows with the length of the run. A track that no longer extends what is written (another run, points
/// removed) is rewritten in full.
@ModelActor
public actor SwiftDataRunDraftStore: RunDraftStore {
    /// A draft from before V9 (everything in the header) is read back as is; `nil` if the header can no longer be read. An
    /// unreadable chunk does not lose the run (#216): the readable chunks are kept, in order, and the draft is rewritten with
    /// them, so the next save extends it without counting the lost points.
    public func load() throws -> RunDraft? {
        guard let header = try modelContext.fetch(FetchDescriptor<StoredRunDraft>()).first,
              var draft = header.decodedPayload() else { return nil }
        guard header.isChunked else { return draft }
        let id = header.id
        let chunks = try modelContext.fetch(FetchDescriptor<StoredRunDraftChunk>(
            predicate: #Predicate { $0.draftID == id }, sortBy: [SortDescriptor(\.order)]))
        let points = chunks.map { chunk in logger.attempt("Points d'un paquet du brouillon illisibles") { try chunk.decodedPoints() } }
        let heartRates = chunks.map { chunk in logger.attempt("FC d'un paquet du brouillon illisibles") { try chunk.decodedHeartRates() } }
        draft.points = points.flatMap { $0 ?? [] }
        draft.heartRates = heartRates.flatMap { $0 ?? [] }
        if points.contains(where: { $0 == nil }) || heartRates.contains(where: { $0 == nil }) {
            // A rewrite that fails does not hold back the resume: the re-read draft is returned, the next save tries again.
            logger.attempt("Brouillon de course non réécrit après un paquet illisible") {
                try rewrite(draft)
                try modelContext.saveOrRollback()
            }
        }
        return draft
    }

    /// The draft of another run is replaced.
    public func save(_ draft: RunDraft) throws {
        let id = draft.sessionID
        try modelContext.delete(model: StoredRunDraft.self, where: #Predicate { $0.id != id })
        try modelContext.delete(model: StoredRunDraftChunk.self, where: #Predicate { $0.draftID != id })
        if let header = try modelContext.first(StoredRunDraft.self, where: #Predicate { $0.id == id }), Self.extends(header, with: draft) {
            try append(draft, to: header)
        } else {
            try rewrite(draft)
        }
        try modelContext.saveOrRollback()
    }

    public func clear() throws {
        try modelContext.delete(model: StoredRunDraft.self)
        try modelContext.delete(model: StoredRunDraftChunk.self)
        try modelContext.saveOrRollback()
    }

    /// True if `draft` extends what is already written in chunks: nothing was removed and the last written point is in place.
    static func extends(_ header: StoredRunDraft, with draft: RunDraft) -> Bool {
        guard header.isChunked, draft.points.count >= header.storedPointCount,
              draft.heartRates.count >= header.storedHeartRateCount else { return false }
        guard header.storedPointCount > 0 else { return true }
        return draft.points[header.storedPointCount - 1].timestamp == header.lastPointAt
    }

    /// Rewrites the header and appends a chunk of the new points and heart rates, if there are any.
    private func append(_ draft: RunDraft, to header: StoredRunDraft) throws {
        let points = draft.points[header.storedPointCount...]
        let heartRates = draft.heartRates[header.storedHeartRateCount...]
        if !points.isEmpty || !heartRates.isEmpty {
            modelContext.insert(try StoredRunDraftChunk(draftID: header.id, order: header.chunkCount, points: points,
                                                        heartRates: heartRates))
            header.chunkCount += 1
        }
        try header.writeHeader(draft)
        record(draft, in: header)
    }

    /// Starts from scratch: the header, and a single chunk with the whole track and all heart rates.
    private func rewrite(_ draft: RunDraft) throws {
        let id = draft.sessionID
        try modelContext.delete(model: StoredRunDraftChunk.self, where: #Predicate { $0.draftID == id })
        let header: StoredRunDraft
        if let existing = try modelContext.first(StoredRunDraft.self, where: #Predicate { $0.id == id }) {
            header = existing
        } else {
            header = StoredRunDraft(id: id)
            modelContext.insert(header)
        }
        header.chunkCount = 0
        header.storedPointCount = 0
        header.storedHeartRateCount = 0
        header.lastPointAt = nil
        header.isChunked = true
        try append(draft, to: header)
    }

    private func record(_ draft: RunDraft, in header: StoredRunDraft) {
        header.storedPointCount = draft.points.count
        header.storedHeartRateCount = draft.heartRates.count
        header.lastPointAt = draft.points.last?.timestamp
    }
}
