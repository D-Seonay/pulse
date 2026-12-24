import Foundation

/// Erases what Pulse wrote to Apple Health. Implemented by `PulseHealth` in M4; stub until then.
public protocol HealthErasing: Sendable {
    func deleteAllSamplesWrittenByPulse() async throws
}

/// Fake that counts calls and throws `error` if provided.
public final class StubHealthEraser: HealthErasing, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private let error: (any Error)?

    public init(error: (any Error)? = nil) {
        self.error = error
    }

    public var callCount: Int {
        lock.withLock { count }
    }

    public func deleteAllSamplesWrittenByPulse() async throws {
        lock.withLock { count += 1 }
        if let error { throw error }
    }
}
