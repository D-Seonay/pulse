import Foundation
import PulseDomain

/// The mixed-day draft in memory, with the writes counted.
public actor InMemoryMixedDraftStore: MixedDraftStore {
    private var draft: MixedDraft?
    public private(set) var saveCount = 0
    private var clearProbe: (@Sendable () -> UUID?)?
    /// What `probeOnClear`'s probe returned at each `clear()`.
    public private(set) var probedAtClear: [UUID?] = []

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
        if let clearProbe { probedAtClear.append(clearProbe()) }
        draft = nil
    }

    /// Runs `probe` at each `clear()`, before the draft goes, to see what other stores hold at that moment.
    public func probeOnClear(_ probe: @escaping @Sendable () -> UUID?) {
        clearProbe = probe
    }
}
