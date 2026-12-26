import Foundation
import PulseDomain
import SwiftData

/// A single, local slot: the draft of the mixed day in progress, rewritten whole at each save.
@ModelActor
public actor SwiftDataMixedDraftStore: MixedDraftStore {
    /// `nil` without a draft or if it can no longer be read.
    public func load() throws -> MixedDraft? {
        try modelContext.fetch(FetchDescriptor<StoredMixedDraft>()).first?.decodedPayload()
    }

    /// The draft of another session is replaced.
    public func save(_ draft: MixedDraft) throws {
        let id = draft.sessionID
        try modelContext.delete(model: StoredMixedDraft.self, where: #Predicate { $0.id != id })
        let row: StoredMixedDraft
        if let existing = try modelContext.first(StoredMixedDraft.self, where: #Predicate { $0.id == id }) {
            row = existing
        } else {
            row = StoredMixedDraft(id: id)
            modelContext.insert(row)
        }
        try row.write(draft)
        try modelContext.saveOrRollback()
    }

    public func clear() throws {
        try modelContext.delete(model: StoredMixedDraft.self)
        try modelContext.saveOrRollback()
    }
}
