import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The habitual fall-asleep time: the median of the night starts of the last 14 nights. Pure: the times come from the given
/// calendar. It is never saved, neither locally nor on iCloud: recomputed at each scheduling from the local Apple Health
/// cache, it does not leave the iPhone (M8 boundary).
public enum HabitualBedtime {
    /// The nights looked at: those whose wake-up falls in the last 14 days, today included.
    public static let windowNights = 14
    /// Under this number of nights, no habitual time: the supplement keeps its fixed time.
    public static let minimumNights = 5
    /// How far the « au coucher » reminder comes before the habitual fall-asleep time.
    public static let leadMinutes = 30
    /// The latest intake time of a late bedtime: before midnight, so the intake stays in the evening's day.
    public static let latestReminderMinutes = 23 * 60 + 55
    /// The median is rounded to 5 minutes.
    static let roundingMinutes = 5
    private static let dayMinutes = 24 * 60

    /// The median of the fall-asleep times, in minutes after midnight, rounded to 5 minutes; `nil` under `minimumNights` nights.
    /// Times are read on a dial that starts at noon: 23:30 and 00:30 give midnight, not noon.
    public static func minutes(fellAsleep: [Date], calendar: Calendar) -> Int? {
        guard fellAsleep.count >= minimumNights else { return nil }
        let unwrapped = fellAsleep.map { dialMinutes($0, calendar: calendar) }.sorted()
        let middle = unwrapped.count / 2
        let median = unwrapped.count.isMultiple(of: 2)
            ? Double(unwrapped[middle - 1] + unwrapped[middle]) / 2
            : Double(unwrapped[middle])
        let rounded = Int((median / Double(roundingMinutes)).rounded()) * roundingMinutes
        return rounded % dayMinutes
    }

    /// The time of a date on the dial that starts at noon: before noon, one more day is counted (00:30 becomes 24:30).
    static func dialMinutes(_ date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return minutes < dayMinutes / 2 ? minutes + dayMinutes : minutes
    }

    /// The time of the « au coucher » reminder that follows the nights: `leadMinutes` before the habitual time, in minutes after
    /// midnight. Intakes are filed by civil day: a reminder that would fall between midnight and noon (bedtime around 00:30 or
    /// later) is capped at 23:55, otherwise it would move to the start of the day, during the night before.
    public static func reminderMinutes(habitual: Int) -> Int {
        let minutes = ((habitual - leadMinutes) % dayMinutes + dayMinutes) % dayMinutes
        return minutes < dayMinutes / 2 ? latestReminderMinutes : minutes
    }

    /// True when the reminder is capped at 23:55 instead of falling `leadMinutes` before the habitual time.
    public static func isCapped(habitual: Int) -> Bool {
        let minutes = ((habitual - leadMinutes) % dayMinutes + dayMinutes) % dayMinutes
        return minutes < dayMinutes / 2
    }
}

/// Reads the fall-asleep times of the last 14 nights from the local Apple Health cache. Never reads Apple Health: the
/// daily run keeps the cache up to date. A night's start is that of the Night screen (`NightSleepBuilder`).
public struct HabitualBedtimeReader: Sendable {
    private let cache: any HealthSampleCache
    private let calendar: Calendar

    public init(cache: any HealthSampleCache, calendar: Calendar) {
        self.cache = cache
        self.calendar = calendar
    }

    /// The nights whose wake-up falls in the last 14 days, from the most recent to the oldest; none if reading the cache fails.
    public func nights(now: Date) async -> [NightSleep] {
        let today = calendar.startOfDay(for: now)
        // A night starts the day before its wake-up: one day of margin before the oldest.
        guard let start = calendar.date(byAdding: .day, value: -(HabitualBedtime.windowNights + 1), to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: today),
              let cached = try? await cache.samples(kind: .sleep, from: start, to: end) else { return [] }
        let sleep = CachedSampleMapping.sleepIntervals(cached)
        let builder = NightSleepBuilder(calendar: calendar)
        return (0..<HabitualBedtime.windowNights).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).flatMap { builder.night(for: $0, sleep: sleep) }
        }
    }

    /// The starts of the nights whose wake-up falls in the last 14 days; none if reading the cache fails.
    public func fellAsleepTimes(now: Date) async -> [Date] {
        await nights(now: now).map(\.fellAsleep)
    }

    /// The habitual fall-asleep time, in minutes after midnight; `nil` under 5 nights.
    public func minutes(now: Date) async -> Int? {
        HabitualBedtime.minutes(fellAsleep: await fellAsleepTimes(now: now), calendar: calendar)
    }
}
