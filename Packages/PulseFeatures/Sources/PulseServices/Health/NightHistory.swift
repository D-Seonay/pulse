import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The aggregated nights, and the moment of the Apple Health read that produced them (`nil`: rebuilt from the cache).
public struct NightHistorySnapshot: Sendable, Equatable {
    public var nights: [NightSample]
    public var readAt: Date?
    /// The nights older than `nights` that fell in the luteal phases of the last two cycles, in the luteal phase
    /// only (#278): the score and the « Pourquoi » screen compare against them, nothing else reads them. Chronological.
    public var cycleNights: [NightSample]

    public init(nights: [NightSample], readAt: Date?, cycleNights: [NightSample] = []) {
        self.nights = nights
        self.readAt = readAt
        self.cycleNights = cycleNights
    }
}

/// Updates the local cache with anchored Apple Health reads, one signal at a time, then aggregates the last 60 nights from that cache.
/// The raw heart rate, which makes the night's resting heart rate, is only read over `NightSignal.heartRateHistoryDays` days.
///
/// With cycle tracking, the luteal baseline compares the day to the luteal phases of the last two cycles, which fall outside
/// the current 60 days (#278): when that is the case, HRV, resting heart rate and sleep are read over
/// `NightSignal.cycleHistoryDays` days, and the nights of those phases are returned separately (`cycleNights`).
public struct NightHistory: Sendable {
    public static let historyDays = 60

    private let source: any HealthSampleSource
    private let cache: any HealthSampleCache
    private let windows: any HealthReadWindowStore
    private let calendar: Calendar

    /// `windows` keeps how far the last full read of each signal went: the anchor of a 60-day read
    /// brings nothing older, so the widened read must start from zero once. All the `NightHistory` of one
    /// cache must share the same storage, kept and emptied with it (the app gives it that of its preferences): a
    /// full 60-day read kept elsewhere would make the cache look covered over 110. The default value, in
    /// memory, is only for tests and previews.
    public init(source: any HealthSampleSource, cache: any HealthSampleCache, calendar: Calendar,
                windows: any HealthReadWindowStore = InMemoryHealthReadWindowStore()) {
        self.source = source
        self.cache = cache
        self.windows = windows
        self.calendar = calendar
    }

    private struct RawSamples {
        var sdnn: [TimedSample]
        var restingHeartRate: [TimedSample]
        var heartRate: [TimedSample]
        var sleep: [SleepInterval]
    }

    /// Each signal restarts from the anchor kept in the cache: without an anchor (first launch, M3a cache) the read is full and
    /// replaces the signal's cache, otherwise it only brings the changes. A signal that fails keeps its anchor and its cache,
    /// the others move on, and `readAt` stays `nil`. When Health access is revoked, HealthKit reports no error: it
    /// returns nothing new, and the nights keep being built from the cache.
    /// `cycle`: the day's phase and the previous luteal phases, when cycle tracking is on; `nil` otherwise, and the
    /// read stays on 60 days.
    public func refresh(now: Date, cycle: CycleContext? = nil,
                        progress: @Sendable (Double) -> Void = { _ in }) async -> NightHistorySnapshot {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -Self.historyDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let days = (0..<Self.historyDays).compactMap { calendar.date(byAdding: .day, value: $0 - (Self.historyDays - 1), to: today) }
        // The day before the oldest covered day: its night starts in the evening.
        let heartRateStart = calendar.date(byAdding: .day, value: -(NightSignal.heartRateHistoryDays + 1), to: today) ?? today
        let firstDay = days.first ?? today
        let cycleStart = Self.needsCycleHistory(cycle, firstDay: firstDay, calendar: calendar)
            ? calendar.date(byAdding: .day, value: -NightSignal.cycleHistoryDays, to: today) : nil

        var allSucceeded = true
        let signals = NightSignal.allCases
        for (index, signal) in signals.enumerated() {
            let widened = signal.servesCycleBaseline ? cycleStart : nil
            let from = signal == .heartRate ? heartRateStart : widened ?? start
            let succeeded = await sync(signal, from: from, windowDays: widened == nil ? Self.historyDays : NightSignal.cycleHistoryDays,
                                       fetchedAt: now)
            allSucceeded = allSucceeded && succeeded
            progress(Double(index + 1) / Double(signals.count + 1))
        }
        progress(1)
        let raw = await cached(from: start, heartRateFrom: heartRateStart, to: end)
        let aggregator = NightAggregator(calendar: calendar)
        let nights = aggregator.nights(
            days: days, sdnn: raw.sdnn, restingHeartRate: raw.restingHeartRate, heartRate: raw.heartRate, sleep: raw.sleep)
        let lutealDays = cycle?.phase == .luteal
            ? Self.cycleBaselineDays(cycle, before: firstDay, notBefore: cycleStart ?? firstDay, calendar: calendar) : []
        let cycleNights = await self.cycleNights(days: lutealDays, aggregator: aggregator)
        return NightHistorySnapshot(nights: nights, readAt: allSucceeded ? now : nil, cycleNights: cycleNights)
    }

    /// True if a luteal phase of the baseline starts before `firstDay`, the first of the 60 nights.
    static func needsCycleHistory(_ cycle: CycleContext?, firstDay: Date, calendar: Calendar) -> Bool {
        guard let cycle else { return false }
        return RecoveryCalculator.lutealBaselinePhases(of: cycle, calendar: calendar).contains { $0.lowerBound < firstDay }
    }

    /// The days (at midnight) of the luteal phases of the baseline before `firstDay`, and not before `notBefore`, chronological.
    static func cycleBaselineDays(_ cycle: CycleContext?, before firstDay: Date, notBefore earliest: Date,
                                  calendar: Calendar) -> [Date] {
        guard let cycle else { return [] }
        return RecoveryCalculator.lutealBaselinePhases(of: cycle, calendar: calendar).flatMap { phase -> [Date] in
            var days: [Date] = []
            var day = calendar.startOfDay(for: phase.lowerBound)
            while day <= phase.upperBound, day < firstDay {
                if day >= earliest { days.append(day) }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
            return days
        }
    }

    /// The nights of `days` built from the cache, without the raw heart rate (kept 10 days): their resting heart rate
    /// is the Apple sample, the one the luteal baseline already compares against.
    private func cycleNights(days: [Date], aggregator: NightAggregator) async -> [NightSample] {
        guard let first = days.first, let last = days.last,
              let from = calendar.date(byAdding: .day, value: -1, to: first),
              let to = calendar.date(byAdding: .day, value: 1, to: last) else { return [] }
        let raw = await cached(from: from, heartRateFrom: to, to: to)
        return aggregator.nights(days: days, sdnn: raw.sdnn, restingHeartRate: raw.restingHeartRate, sleep: raw.sleep)
    }

    /// Reads a signal's changes from the cache anchor and applies them there in one write; true if both succeeded.
    /// A read wider (`windowDays`) than the signal's last full read ignores the anchor: it starts from zero, once.
    /// Each full read keeps the window it covered.
    private func sync(_ signal: NightSignal, from start: Date, windowDays: Int, fetchedAt: Date) async -> Bool {
        let windowIsCurrent = windowDays <= Self.historyDays || (windows.days(for: signal.kind) ?? 0) >= windowDays
        let anchor = windowIsCurrent ? try? await cache.anchor(for: signal.kind) : nil
        do {
            var changes = try await source.changes(of: signal, since: anchor, from: start)
            changes.added = changes.added.map { sample in
                var stamped = sample
                stamped.fetchedAt = fetchedAt
                return stamped
            }
            try await cache.apply(changes)
            if changes.isFullRead, signal.servesCycleBaseline { windows.save(days: windowDays, for: signal.kind) }
            return true
        } catch {
            return false
        }
    }

    private func cached(from: Date, heartRateFrom: Date, to: Date) async -> RawSamples {
        let sdnn = (try? await cache.samples(kind: .sdnn, from: from, to: to)) ?? []
        let restingHeartRate = (try? await cache.samples(kind: .restingHeartRate, from: from, to: to)) ?? []
        let heartRate = (try? await cache.samples(kind: .heartRate, from: heartRateFrom, to: to)) ?? []
        let sleep = (try? await cache.samples(kind: .sleep, from: from, to: to)) ?? []
        return RawSamples(sdnn: CachedSampleMapping.timedSamples(sdnn),
                          restingHeartRate: CachedSampleMapping.timedSamples(restingHeartRate),
                          heartRate: CachedSampleMapping.timedSamples(heartRate),
                          sleep: CachedSampleMapping.sleepIntervals(sleep))
    }
}
