import Foundation
import PulseDomain

/// Reads runs and bike rides from Apple Health in the local cache, then aligns them with the sessions (spec M6 §3): a new
/// workout becomes an `appleHealth` session, a workout deleted in Apple Health takes its session with it.
public struct WorkoutHistory: Sendable {
    /// The window read: one year, so that statistics and run records see old outings (spec M7 §6).
    public static let historyDays = 365

    private let source: any HealthWorkoutSource
    private let cache: any HealthSampleCache
    private let workouts: any WorkoutRepository
    private let profiles: any ProfileRepository
    private let windows: any HealthReadWindowStore
    private let calendar: Calendar
    /// The app's identifier: its own workouts, written to Apple Health, are not imported again (spec V2a §5.3).
    private let ownBundleIdentifier: String?

    public init(source: any HealthWorkoutSource, cache: any HealthSampleCache, workouts: any WorkoutRepository,
                profiles: any ProfileRepository, windows: any HealthReadWindowStore, calendar: Calendar,
                ownBundleIdentifier: String? = nil) {
        self.source = source
        self.cache = cache
        self.workouts = workouts
        self.profiles = profiles
        self.windows = windows
        self.calendar = calendar
        self.ownBundleIdentifier = ownBundleIdentifier
    }

    /// One type at a time: a type whose cache read or write fails keeps its sessions as they are. Other workouts (`.otherWorkout`)
    /// go only into the cache: the load reads them there (`HealthActivities`). Returns true if a session was added, changed or
    /// deleted.
    @discardableResult
    public func refresh(now: Date) async -> Bool {
        let start = calendar.date(byAdding: .day, value: -Self.historyDays, to: calendar.startOfDay(for: now)) ?? now
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let birthDate = (try? await profiles.load())?.birthDate
        var changed = false
        for signal in WorkoutSignal.allCases {
            let synced = await sync(signal.kind, sessionKind: signal.sessionKind, window: DateInterval(start: start, end: end),
                                    fetchedAt: now) { anchor in
                try await source.workoutChanges(of: signal, since: anchor, from: start)
            }
            guard synced else { continue }
            changed = await align(signal, from: start, to: end, now: now, birthDate: birthDate) || changed
        }
        await sync(.otherWorkout, sessionKind: nil, window: DateInterval(start: start, end: end), fetchedAt: now) { anchor in
            try await source.otherWorkoutChanges(since: anchor, from: start)
        }
        return changed
    }

    /// `sessionKind`: the type of the sessions imported from this sample type, `nil` for a type kept in the cache only.
    /// `window`: the window read, where to look for imported sessions.
    @discardableResult
    private func sync(_ kind: HealthSampleKind, sessionKind: SessionKind?, window: DateInterval, fetchedAt: Date,
                      read: (Data?) async throws -> HealthSampleChanges) async -> Bool {
        // A window read that is narrower than today's (60 days before M7, or none): the anchor is ignored, the read is complete and
        // the cache replaces the type. The window is recorded only once the cache is written, so a failure is retried.
        let windowIsCurrent = (windows.days(for: kind) ?? 0) >= Self.historyDays
        let anchor = windowIsCurrent ? try? await cache.anchor(for: kind) : nil
        do {
            var changes = try await read(anchor)
            // Apple Health cannot tell a revoked access from deleted workouts: a full read (widened window or unreadable anchor) that
            // returns nothing while the cache held some must not take the imported sessions (and their RPE, their notes) with it. The
            // cache and the imported sessions are both local, but the cache can be emptied without the local store (partial reinstall,
            // purged cache): the imported sessions are then there and the cache is empty. In both cases nothing is applied or recorded,
            // and the read is retried on the next run.
            if changes.isFullRead, changes.added.isEmpty {
                let cached = try await cache.samples(kind: kind, from: .distantPast, to: .distantFuture)
                if !cached.isEmpty { return false }
                if let sessionKind {
                    let sessions = try await workouts.sessions(from: window.start, to: window.end)
                    if sessions.contains(where: { $0.source == .appleHealth && $0.kind == sessionKind }) { return false }
                }
            }
            changes.added = changes.added.map { sample in
                var stamped = sample
                stamped.fetchedAt = fetchedAt
                return stamped
            }
            try await cache.apply(changes)
            windows.save(days: Self.historyDays, for: kind)
            return true
        } catch {
            return false
        }
    }

    /// Adds, updates or deletes the sessions of the type started in the window so that they follow the cache.
    private func align(_ signal: WorkoutSignal, from start: Date, to end: Date, now: Date, birthDate: Date?) async -> Bool {
        guard let cached = try? await cache.samples(kind: signal.kind, from: start, to: end),
              let sessions = try? await workouts.sessions(from: start, to: end) else { return false }
        let imported = sessions.filter { $0.source == .appleHealth && $0.kind == signal.sessionKind }
        // Two devices that import the same workout before syncing make two sessions: the one with an RPE or a note entered in Pulse
        // is kept, otherwise the oldest.
        let (byUUID, duplicates) = HealthImportDuplicates.split(imported, uuid: \.healthKitUUID, isPreferred: Self.isPreferred)
        // A workout written by Pulse is not imported, and a workout written by two apps is imported only once
        // (`HealthWorkoutDuplicates`): the already imported session of the discarded one leaves as « disparue », unless it holds an entry.
        let own = cached.filter { ownBundleIdentifier == nil || $0.sourceBundleID != ownBundleIdentifier }
        let samples = HealthWorkoutDuplicates.resolve(own) { sample in
            sample.healthKitUUID.flatMap { byUUID[$0] }.map(Self.hasUserData) ?? false
        }
        var changed = await delete(duplicates.map(\.id))
        var seen = Set<String>()
        for sample in samples {
            guard let uuid = sample.healthKitUUID, seen.insert(uuid).inserted else { continue }
            let maxHeartRate = EstimatedRPE.maxHeartRate(birthDate: birthDate, at: sample.start, calendar: calendar)
            let session = Self.session(from: sample, signal: signal, existing: byUUID[uuid], maxHeartRate: maxHeartRate, now: now)
            guard session != byUUID[uuid] else { continue }
            if (try? await workouts.save(session)) != nil { changed = true }
        }
        // The kept sessions whose workout is no longer in the cache (deleted in Apple Health), and those without an identifier.
        let gone = byUUID.filter { !seen.contains($0.key) }.values.map(\.id) + imported.filter { $0.healthKitUUID == nil }.map(\.id)
        return await delete(gone) || changed
    }

    /// Returns true if at least one session was deleted.
    private func delete(_ ids: [UUID]) async -> Bool {
        var deleted = false
        for id in ids.sorted(by: { $0.uuidString < $1.uuidString }) {
            deleted = (try? await workouts.delete(id: id)) != nil || deleted
        }
        return deleted
    }

    /// The session of a workout read. An existing session keeps its identifier, its creation, its RPE and its note entered
    /// in Pulse; only the fields read from Apple Health follow the workout.
    static func session(from sample: CachedHealthSample, signal: WorkoutSignal, existing: WorkoutSession?, maxHeartRate: Double,
                        now: Date) -> WorkoutSession {
        var session = existing ?? WorkoutSession(
            startedAt: sample.start, kind: signal.sessionKind, source: .appleHealth, status: .completed,
            title: title(of: signal), createdAt: now, updatedAt: now)
        let previous = session
        session.startedAt = sample.start
        session.endedAt = sample.end
        session.durationMinutes = sample.durationMinutes ?? sample.end.timeIntervalSince(sample.start) / 60
        session.distanceMeters = sample.distanceMeters
        session.averageHeartRate = sample.averageHeartRate
        session.estimatedRPE = EstimatedRPE.rpe(averageHeartRate: sample.averageHeartRate, maxHeartRate: maxHeartRate)
        session.healthKitUUID = sample.healthKitUUID
        if existing != nil, session != previous { session.updatedAt = now }
        return session
    }

    /// True if `lhs` comes before `rhs` among duplicate sessions: first the one with what was entered, then the oldest.
    static func isPreferred(_ lhs: WorkoutSession, over rhs: WorkoutSession) -> Bool {
        let lhsTyped = hasUserData(lhs), rhsTyped = hasUserData(rhs)
        if lhsTyped != rhsTyped { return lhsTyped }
        return lhs.createdAt < rhs.createdAt
    }

    private static func hasUserData(_ session: WorkoutSession) -> Bool {
        session.overallRPE != nil || !(session.note ?? "").isEmpty
    }

    static func title(of signal: WorkoutSignal) -> String {
        switch signal {
        case .run: String(localized: "Course", bundle: .module)
        case .ride: String(localized: "Vélo", bundle: .module)
        }
    }
}
