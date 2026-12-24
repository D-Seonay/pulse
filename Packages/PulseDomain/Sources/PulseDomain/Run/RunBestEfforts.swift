import Foundation

/// The best time of a run over a distance, measured on a continuous segment of its track.
public struct RunBestEffort: Sendable, Equatable, Codable {
    public var meters: Double
    public var seconds: Double

    public init(meters: Double, seconds: Double) {
        self.meters = meters
        self.seconds = seconds
    }
}

/// The best segments of a Pulse run (5 km, 10 km, half marathon), computed once from its track. A distance longer than the run
/// is not listed; a run shorter than all of them keeps an empty list, so it is not recomputed.
public struct RunBestEfforts: Sendable, Equatable, Codable, Identifiable {
    /// The session identifier.
    public var id: UUID
    public var efforts: [RunBestEffort]

    public init(id: UUID, efforts: [RunBestEffort]) {
        self.id = id
        self.efforts = efforts
    }

    /// The time of the best segment of `meters`, if one was found.
    public func seconds(for meters: Double) -> Double? {
        efforts.first { $0.meters == meters }?.seconds
    }
}

/// The local cache of best segments, filled at the end of a run and at the day change: Stats reads it without rereading the
/// tracks. It holds only durations, never a position, and does not go to iCloud.
public protocol RunBestEffortStore: Sendable {
    /// All the runs already computed, by session identifier.
    func all() async -> [UUID: RunBestEfforts]
    /// Adds or replaces the given runs.
    func save(_ efforts: [RunBestEfforts]) async
    /// Forgets the given runs (deleted sessions).
    func remove(_ sessionIDs: Set<UUID>) async
}

/// In-memory fake, for tests and previews.
public actor InMemoryRunBestEffortStore: RunBestEffortStore {
    public private(set) var stored: [UUID: RunBestEfforts]
    /// The number of calls to `save`, to check that a full cache is not rewritten.
    public private(set) var saveCount = 0

    public init(_ efforts: [RunBestEfforts] = []) {
        stored = Dictionary(efforts.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    public func all() async -> [UUID: RunBestEfforts] {
        stored
    }

    public func save(_ efforts: [RunBestEfforts]) async {
        saveCount += 1
        for effort in efforts { stored[effort.id] = effort }
    }

    public func remove(_ sessionIDs: Set<UUID>) async {
        for id in sessionIDs { stored[id] = nil }
    }
}
