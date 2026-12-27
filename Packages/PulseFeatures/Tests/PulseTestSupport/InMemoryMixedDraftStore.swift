import Foundation
import PulseDomain

/// The mixed-day draft in memory, with the writes counted.
public actor InMemoryMixedDraftStore: MixedDraftStore {
    private var draft: MixedDraft?
    public private(set) var saveCount = 0

    public init(_ draft: MixedDraft? = nil) {
        self.draft = draft
    }

    public func load() async throws -> MixedDraft? {
        draft
    }

    public func save(_ draft: MixedDraft) async throws {
        saveCount += 1
        self.draft = draft
    }

    public func clear() async throws {
        draft = nil
    }
}
