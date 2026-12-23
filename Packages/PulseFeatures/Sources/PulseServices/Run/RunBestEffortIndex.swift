import Foundation
import PulseDomain

/// Keeps the cache of the best run segments up to date (5 km, 10 km, half marathon): in the day pass, each Pulse run that has
/// a track, and each Apple Health run when the source can read its route, is computed once if it has no entry yet,
/// and the sessions that disappeared are forgotten. Stats and Profile then read the cache without reading the routes again.
public struct RunBestEffortIndex: Sendable {
    private let workouts: any WorkoutRepository
    private let tracks: any RunTrackRepository
    private let store: any RunBestEffortStore
    private let health: (any HealthRunPathSource)?

    /// Without `health`, the Apple Health runs are not read: their records stay at the average pace.
    public init(workouts: any WorkoutRepository, tracks: any RunTrackRepository, store: any RunBestEffortStore,
                health: (any HealthRunPathSource)? = nil) {
        self.workouts = workouts
        self.tracks = tracks
        self.store = store
        self.health = health
    }

    /// Past this delay after the run, a missing track will no longer arrive from iCloud: the run is marked as processed.
    public static let missingTrackGrace: TimeInterval = 3 * 86_400

    /// The number of Apple Health runs read per pass, from the most recent to the oldest: a first pass over
    /// years of runs is spread over the following ones.
    public static let healthRunsPerPass = 30

    /// Computes the missing runs and returns their count. A read that fails leaves the cache as it is: the run is
    /// tried again at the next pass. A run with no usable track or samples is kept with an empty list (its records
    /// stay at the average pace), so that it is not read again at each pass.
    @discardableResult
    public func refresh(now: Date) async -> Int {
        // The cache is read before the sessions: a run finished between the two reads, already stored in the cache with its raw
        // points, is not taken for a session that disappeared.
        let cached = await store.all()
        // The headers are enough (kind, status, source, distance, dates): no set is read at each pass (#214).
        guard let sessions = try? await workouts.sessionHeaders(from: .distantPast, to: .distantFuture) else { return 0 }
        let completed = sessions.filter { $0.kind == .run && $0.status == .completed }
        let runs = completed.filter { $0.source == .pulse }
        let healthRuns = health == nil ? [] : completed.filter { $0.source == .appleHealth && $0.healthKitUUID != nil }
        let gone = Set(cached.keys).subtracting((runs + healthRuns).map(\.id))
        if !gone.isEmpty { await store.remove(gone) }

        var computed: [RunBestEfforts] = []
        for run in runs where cached[run.id] == nil {
            // Under 5 km, no segment to look for: the track is not read.
            guard let meters = run.distanceMeters, meters >= Self.distances[0] else { continue }
            let fetched: RunTrack?
            do {
                fetched = try await tracks.track(for: run.id)
            } catch {
                continue
            }
            if let track = fetched, track.points.count >= 2 {
                computed.append(Self.efforts(of: track, session: run))
            } else if fetched != nil || now.timeIntervalSince(run.endedAt ?? run.startedAt) > Self.missingTrackGrace {
                // A track without enough points, or missing too long after the run: nothing to look for, once and for all.
                computed.append(RunBestEfforts(id: run.id, efforts: []))
            }
            // Otherwise the track has not arrived from iCloud yet: the run is read again at the next pass.
        }
        computed += await healthEfforts(healthRuns.filter { cached[$0.id] == nil })
        // A run finished during the pass may have stored its segments in the meantime, more accurate (raw points): they stay.
        let latest = computed.isEmpty ? [:] : await store.all()
        computed.removeAll { latest[$0.id] != nil }
        if !computed.isEmpty { await store.save(computed) }
        return computed.count
    }

    /// The best segments of the Apple Health runs not yet computed, at most `healthRunsPerPass` per pass. A
    /// workout that disappeared from Apple Health, or has no route, is kept with an empty list.
    private func healthEfforts(_ runs: [WorkoutSession]) async -> [RunBestEfforts] {
        guard let health else { return [] }
        var computed: [RunBestEfforts] = []
        var reads = 0
        for run in runs.sorted(by: { $0.startedAt > $1.startedAt }) {
            guard let uuid = run.healthKitUUID, let meters = run.distanceMeters, meters >= Self.distances[0] else { continue }
            guard reads < Self.healthRunsPerPass else { break }
            reads += 1
            let path: HealthRunPath?
            do {
                path = try await health.runPath(healthKitUUID: uuid)
            } catch {
                continue
            }
            computed.append(Self.efforts(of: path ?? HealthRunPath(), session: run))
        }
        return computed
    }

    /// The distances searched, from the shortest to the longest.
    public static var distances: [Double] { RunDistance.allCases.map(\.rawValue) }

    /// The best segments of a series of moments; a distance not covered is omitted.
    public static func efforts(sessionID: UUID, samples: [RunSegmentSample]) -> RunBestEfforts {
        RunBestEfforts(id: sessionID, efforts: distances.compactMap { meters in
            RunSegments.fastest(meters: meters, in: samples).map { RunBestEffort(meters: meters, seconds: $0) }
        })
    }

    /// The best segments of a recorded track. The track does not keep the pauses: a segment that crosses one counts
    /// their duration, and the distance covered during a pause is dropped (not too fast for a run, track shortened to the
    /// session distance). The segment is therefore at worst slower than reality, never faster.
    public static func efforts(of track: RunTrack, session: WorkoutSession) -> RunBestEfforts {
        efforts(sessionID: session.id, samples: RunSegments.samples(from: track.points, totalMeters: session.distanceMeters,
                                                                     maxSpeed: RunTrackBuilder.maxSpeed))
    }

    /// The best segments of an Apple Health run: from its distance samples, otherwise from its track, shortened
    /// to the session distance. A pause counts as time: the segment is at worst slower than reality, never faster.
    public static func efforts(of path: HealthRunPath, session: WorkoutSession) -> RunBestEfforts {
        let distances = RunSegments.samples(from: path.distances, maxSpeed: RunTrackBuilder.maxSpeed)
        // A single sample (two moments) over the whole outing only gives its average pace: it does not make a segment.
        let samples = distances.count > 2
            ? distances
            : RunSegments.samples(from: path.route, totalMeters: session.distanceMeters, maxSpeed: RunTrackBuilder.maxSpeed)
        return efforts(sessionID: session.id, samples: samples)
    }
}

/// The cache in `UserDefaults`, a single JSON key: a few durations per run, no position. Only the suite name is
/// kept (`UserDefaults` is not `Sendable`); the full erase empties the whole suite. An actor: two writes do not
/// step on each other.
public actor UserDefaultsRunBestEffortStore: RunBestEffortStore {
    static let key = "pulse.runBestEfforts.v1"
    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public func all() async -> [UUID: RunBestEfforts] {
        load()
    }

    private func load() -> [UUID: RunBestEfforts] {
        guard let data = defaults.data(forKey: Self.key),
              let list = try? JSONDecoder().decode([RunBestEfforts].self, from: data) else { return [:] }
        return Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    public func save(_ efforts: [RunBestEfforts]) async {
        var stored = load()
        for effort in efforts { stored[effort.id] = effort }
        write(stored)
    }

    public func remove(_ sessionIDs: Set<UUID>) async {
        var stored = load()
        for id in sessionIDs { stored[id] = nil }
        write(stored)
    }

    private func write(_ stored: [UUID: RunBestEfforts]) {
        let list = stored.values.sorted { $0.id.uuidString < $1.id.uuidString }
        guard let data = try? JSONEncoder().encode(list) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
