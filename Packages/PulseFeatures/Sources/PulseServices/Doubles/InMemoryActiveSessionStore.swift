import Foundation
import PulseDomain

/// The session in progress in memory: a single snapshot, replaced on each write.
public actor InMemoryActiveSessionStore: ActiveSessionStore {
    private var snapshot: ActiveSessionSnapshot?

    public init(_ snapshot: ActiveSessionSnapshot? = nil) {
        self.snapshot = snapshot
    }

    public func load() async throws -> ActiveSessionSnapshot? {
        snapshot
    }

    public func save(_ snapshot: ActiveSessionSnapshot) async throws {
        self.snapshot = snapshot
    }

    public func clear() async throws {
        snapshot = nil
    }
}
