import Foundation
import PulseDomain

/// A relocation of Apple Health values that records its calls, for tests (spec M8 §5.2).
public actor RecordingHealthDataRelocation: HealthDataRelocating {
    public struct Failure: Error {}

    public private(set) var callCount = 0
    private let result: Bool
    private let fails: Bool
    private let onCall: (@Sendable () async -> Void)?

    /// `onCall` runs on every call, before the response: a test reads there the state of the rest of the run at that moment.
    public init(result: Bool = false, fails: Bool = false, onCall: (@Sendable () async -> Void)? = nil) {
        self.result = result
        self.fails = fails
        self.onCall = onCall
    }

    public func relocate() async throws -> Bool {
        callCount += 1
        await onCall?()
        if fails { throw Failure() }
        return result
    }
}
