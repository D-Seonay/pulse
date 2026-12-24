import Foundation
import PulseDomain

/// The last data read for an Apple Health type. HealthKit never says whether reading is denied: this is not an
/// authorization (spec M7 §14).
public struct HealthKindStatus: Sendable, Equatable, Identifiable {
    public var kind: HealthSampleKind
    public var latest: Date?
    public var id: HealthSampleKind { kind }

    public init(kind: HealthSampleKind, latest: Date?) {
        self.kind = kind
        self.latest = latest
    }
}

/// The state of the Apple Health reading, rebuilt from the local cache.
public struct HealthReadStatus: Sendable, Equatable {
    /// One state per `HealthSampleKind.allCases`, in that order.
    public var kinds: [HealthKindStatus]
    /// The most recent `fetchedAt` of the cache; `nil` when nothing has been read.
    public var lastRead: Date?

    public init(kinds: [HealthKindStatus], lastRead: Date?) {
        self.kinds = kinds
        self.lastRead = lastRead
    }

    /// `latest`: the start of the last sample of the type, except for sleep, where a night starts the day before: we take the
    /// end (the wake-up), which falls on the day of the data.
    public static func read(cache: any HealthSampleCache) async throws -> HealthReadStatus {
        var kinds: [HealthKindStatus] = []
        var lastRead: Date?
        for kind in HealthSampleKind.allCases {
            let samples = try await cache.samples(kind: kind, from: .distantPast, to: .distantFuture)
            let latest = samples.map { kind == .sleep ? $0.end : $0.start }.max()
            kinds.append(HealthKindStatus(kind: kind, latest: latest))
            if let fetched = samples.map(\.fetchedAt).max() { lastRead = max(lastRead ?? fetched, fetched) }
        }
        return HealthReadStatus(kinds: kinds, lastRead: lastRead)
    }
}
