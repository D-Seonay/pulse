import Foundation
import PulseDomain

/// A profile repository whose next read can wait: it reads first, then stays suspended until `releaseGate()` and
/// returns what it had read, stale if the test wrote in the meantime. Shared by the tab test targets, which check
/// that a reload requested during a read does happen.
public actor GatedProfileRepository: ProfileRepository {
    private let base: any ProfileRepository
    private var gateArmed = false
    private var gate: CheckedContinuation<Void, Never>?
    public private(set) var reads = 0

    public init(base: any ProfileRepository) {
        self.base = base
    }

    /// The next read waits for `releaseGate()`.
    public func armGate() { gateArmed = true }

    public var isSuspended: Bool { gate != nil }

    public func releaseGate() {
        gate?.resume()
        gate = nil
    }

    /// Waits until a read is suspended; false if none is after five seconds (a regression fails instead of blocking the
    /// suite).
    public func waitUntilSuspended() async -> Bool {
        var polls = 0
        while gate == nil {
            polls += 1
            guard polls < 5_000 else { return false }
            try? await Task.sleep(for: .milliseconds(1))
        }
        return true
    }

    public func load() async throws -> UserProfile? {
        reads += 1
        let loaded = try await base.load()
        if gateArmed {
            gateArmed = false
            await withCheckedContinuation { gate = $0 }
        }
        return loaded
    }

    public func save(_ profile: UserProfile) async throws {
        try await base.save(profile)
    }

    public func delete(id: UUID) async throws {
        try await base.delete(id: id)
    }

    @discardableResult
    public func update(_ transform: @Sendable (inout UserProfile) throws -> Void) async throws -> ProfileUpdate? {
        try await base.update(transform)
    }
}
