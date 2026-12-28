import Foundation
import PulseDomain
import SwiftData

/// The draft of the mixed day in progress, local only, in a single row. `id` is the session's, a unique key (the local store
/// is not subject to the CloudKit rules). Unlike the run draft, it is not split into chunks: a mixed draft holds no track, only
/// the circuit, the pauses and the step ends, and stays small.
@Model
public final class StoredMixedDraft {
    @Attribute(.unique) public var id: UUID = UUID()
    /// The `MixedDraft` as JSON.
    public var payload: Data = Data()
    public var updatedAt: Date = Date()

    public init(id: UUID) {
        self.id = id
    }

    func write(_ draft: MixedDraft) throws {
        payload = try JSONEncoder().encode(draft)
        updatedAt = draft.updatedAt
    }

    /// The draft; `nil` if it can no longer be read.
    func decodedPayload() -> MixedDraft? {
        logger.attempt("Mixed draft unreadable") { try JSONDecoder().decode(MixedDraft.self, from: payload) }
    }
}
