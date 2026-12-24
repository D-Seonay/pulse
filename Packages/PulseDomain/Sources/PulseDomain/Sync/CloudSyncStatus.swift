import Foundation

/// What prevents iCloud sync, brought down to the cases we know how to explain.
public enum CloudSyncProblem: String, Sendable, Equatable, Codable, CaseIterable {
    /// iCloud storage is full.
    case quotaExceeded
    /// No iCloud account, or account temporarily unavailable.
    case noAccount
    /// No network, or iCloud unreachable.
    case network
    /// iCloud overloaded or asking to wait (too many requests, busy zone, service unavailable): it will resume by itself.
    case busy
    /// Some of the records did not go through.
    case partialFailure
    /// Everything else.
    case other
}

/// A finished sync (import, export or setup): successful if `problem` is nil.
public struct CloudSyncEvent: Sendable, Equatable {
    public var endDate: Date
    public var problem: CloudSyncProblem?

    public init(endDate: Date, problem: CloudSyncProblem?) {
        self.endDate = endDate
        self.problem = problem
    }
}

/// The last successful sync and the last error, kept from one launch to the next.
public struct CloudSyncStatus: Sendable, Equatable, Codable {
    /// Beyond this, an error with no success since is durable: it may show elsewhere than in « Mes données ».
    public static let durableErrorAge: TimeInterval = 24 * 3_600

    public var lastSuccess: Date?
    /// The error of the last sync, if it failed; nil after a success.
    public var lastError: CloudSyncProblem?
    public var lastErrorAt: Date?
    /// The first failure of the current series, with no success since.
    public var failingSince: Date?

    public init(lastSuccess: Date? = nil, lastError: CloudSyncProblem? = nil, lastErrorAt: Date? = nil, failingSince: Date? = nil) {
        self.lastSuccess = lastSuccess
        self.lastError = lastError
        self.lastErrorAt = lastErrorAt
        self.failingSince = failingSince
    }

    /// Records a finished sync; an event older than the last one recorded is ignored.
    public mutating func record(_ event: CloudSyncEvent) {
        let latest = [lastSuccess, lastErrorAt].compactMap { $0 }.max()
        if let latest, event.endDate < latest { return }
        if let problem = event.problem {
            lastError = problem
            lastErrorAt = event.endDate
            if failingSince == nil { failingSince = event.endDate }
        } else {
            lastSuccess = event.endDate
            lastError = nil
            lastErrorAt = nil
            failingSince = nil
        }
    }

    /// True if sync has been failing for more than 24 h with no success.
    public func isDurableError(at now: Date) -> Bool {
        guard lastError != nil, let failingSince else { return false }
        return now.timeIntervalSince(failingSince) >= Self.durableErrorAge
    }
}

/// The state of the device's iCloud sync.
public protocol CloudSyncMonitoring: Sendable {
    /// `nil` when data does not go to iCloud (simulator, local mode, fallback store).
    func status() async -> CloudSyncStatus?
}

/// No iCloud: the state is never shown.
public struct NoCloudSync: CloudSyncMonitoring {
    public init() {}

    public func status() async -> CloudSyncStatus? { nil }
}
