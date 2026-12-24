import Foundation
import PulseDomain

/// Reads weight and body fat from Apple Health in the local cache, then aligns them with the measurements (spec M7 §14), like
/// `WorkoutHistory` does for runs: a new sample becomes an `appleHealth` measurement, a sample deleted in
/// Apple Health takes its measurement with it. Measurements entered in Pulse are never read or written.
public struct BodyHistory: Sendable {
    /// The window read: one year, like runs.
    public static let historyDays = 365

    private let source: any HealthBodySource
    private let cache: any HealthSampleCache
    private let measurements: any BodyMeasurementRepository
    private let profiles: any ProfileRepository
    private let windows: any HealthReadWindowStore
    private let calendar: Calendar

    public init(source: any HealthBodySource, cache: any HealthSampleCache, measurements: any BodyMeasurementRepository,
                profiles: any ProfileRepository, windows: any HealthReadWindowStore, calendar: Calendar) {
        self.source = source
        self.cache = cache
        self.measurements = measurements
        self.profiles = profiles
        self.windows = windows
        self.calendar = calendar
    }

    /// One signal at a time: a signal whose cache read or write fails keeps its measurements as they are. Returns true if
    /// a measurement was added, changed or deleted.
    @discardableResult
    public func refresh(now: Date) async -> Bool {
        let start = calendar.date(byAdding: .day, value: -Self.historyDays, to: calendar.startOfDay(for: now)) ?? now
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        var changed = false
        for signal in BodySignal.allCases {
            guard await sync(signal, from: start, to: end, fetchedAt: now) else { continue }
            changed = await align(signal, from: start, to: end, now: now) || changed
        }
        // `UserProfile.weightKg` follows the manual weigh-ins, on every run and not only when a measurement changes: the
        // move of the Apple Health weigh-ins out of iCloud may have happened without this run adding anything. A failure here does not
        // change what the run returns.
        try? await ProfileWeightSync.apply(measurements: measurements, profiles: profiles, now: now, calendar: calendar)
        return changed
    }

    private func sync(_ signal: BodySignal, from start: Date, to end: Date, fetchedAt: Date) async -> Bool {
        // A window read that is narrower than today's (or none): the anchor is ignored and the read is full. The
        // window is only kept once the cache is written, so a failure is retried.
        let windowIsCurrent = (windows.days(for: signal.kind) ?? 0) >= Self.historyDays
        let anchor = windowIsCurrent ? try? await cache.anchor(for: signal.kind) : nil
        do {
            var changes = try await source.bodyChanges(of: signal, since: anchor, from: start)
            // Apple Health cannot tell a revoked access from deleted weigh-ins: a full read that returns nothing while the
            // cache held some must not take the imported measurements with it. The cache and the imported measurements are both local, but
            // the cache can be emptied without the local store (partial reinstall, purged cache): the imported measurements are
            // then there and the cache is empty. In both cases nothing is applied or kept, the read is retried.
            if changes.isFullRead, changes.added.isEmpty {
                let cached = try await cache.samples(kind: signal.kind, from: .distantPast, to: .distantFuture)
                if !cached.isEmpty { return false }
                let stored = try await measurements.measurements(from: start, to: end)
                if stored.contains(where: { Self.isImported($0, signal: signal) }) { return false }
            }
            changes.added = changes.added.map { sample in
                var stamped = sample
                stamped.fetchedAt = fetchedAt
                return stamped
            }
            try await cache.apply(changes)
            windows.save(days: Self.historyDays, for: signal.kind)
            return true
        } catch {
            return false
        }
    }

    /// Adds, updates or deletes the signal's `appleHealth` measurements dated in the window so that they follow the cache.
    private func align(_ signal: BodySignal, from start: Date, to end: Date, now: Date) async -> Bool {
        guard let samples = try? await cache.samples(kind: signal.kind, from: start, to: end),
              let stored = try? await measurements.measurements(from: start, to: end) else { return false }
        let imported = stored.filter { Self.isImported($0, signal: signal) }
        // Two devices that import the same weigh-in before syncing make two measurements: the oldest is kept.
        let (byUUID, duplicates) = HealthImportDuplicates.split(imported, uuid: \.healthKitUUID) { $0.createdAt < $1.createdAt }
        var changed = await delete(duplicates.map(\.id))
        var seen = Set<String>()
        for sample in samples {
            guard let uuid = sample.healthKitUUID, sample.value != nil, seen.insert(uuid).inserted else { continue }
            let measurement = Self.measurement(from: sample, signal: signal, existing: byUUID[uuid], now: now)
            guard measurement != byUUID[uuid] else { continue }
            if (try? await measurements.save(measurement)) != nil { changed = true }
        }
        // The kept measurements whose sample is no longer in the cache (deleted in Apple Health), and those without an identifier.
        let gone = byUUID.filter { !seen.contains($0.key) }.values.map(\.id) + imported.filter { $0.healthKitUUID == nil }.map(\.id)
        return await delete(gone) || changed
    }

    /// Returns true if at least one measurement was deleted.
    private func delete(_ ids: [UUID]) async -> Bool {
        var deleted = false
        for id in ids.sorted(by: { $0.uuidString < $1.uuidString }) {
            deleted = (try? await measurements.delete(id: id)) != nil || deleted
        }
        return deleted
    }

    /// The measurement of a read sample. An existing measurement keeps its identifier and its creation; only the date and the
    /// value read from Apple Health follow it.
    static func measurement(from sample: CachedHealthSample, signal: BodySignal, existing: BodyMeasurement?, now: Date) -> BodyMeasurement {
        var measurement = existing ?? BodyMeasurement(date: sample.start, source: .appleHealth, createdAt: now, updatedAt: now)
        let previous = measurement
        measurement.date = sample.start
        switch signal {
        case .bodyMass: measurement.weightKg = sample.value
        case .bodyFat: measurement.bodyFatPercent = sample.value
        }
        measurement.healthKitUUID = sample.healthKitUUID
        if existing != nil, measurement != previous { measurement.updatedAt = now }
        return measurement
    }

    /// A measurement imported from Apple Health that carries a value of the signal.
    private static func isImported(_ measurement: BodyMeasurement, signal: BodySignal) -> Bool {
        measurement.source == .appleHealth && value(of: measurement, signal: signal) != nil
    }

    private static func value(of measurement: BodyMeasurement, signal: BodySignal) -> Double? {
        switch signal {
        case .bodyMass: measurement.weightKg
        case .bodyFat: measurement.bodyFatPercent
        }
    }
}
