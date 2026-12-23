import Foundation
import PulseDomain

/// Glues back onto each score the fall-asleep and wake-up times of its night, at export time. A night is attached to the day
/// of its wake-up (`NightSleep.day`), like the score. A score without a night (cleared cache, night older than the cache) keeps
/// its times empty.
enum NightTimesJoin {
    /// `keys`: the civil day key of each score (#291), by identifier. A score written in another time zone carries midnight of
    /// that zone, which falls on another day in the export one: its key says its real day. Without a key, the day of `day` in the
    /// export time zone.
    static func fill(_ recoveries: [DailyRecovery], keys: [UUID: String] = [:], with nights: [NightSleep],
                     calendar: Calendar) -> [DailyRecovery] {
        guard !nights.isEmpty else { return recoveries }
        var byDay: [String: NightSleep] = [:]
        for night in nights { byDay[DayKey.key(for: night.day, calendar: calendar)] = night }
        return recoveries.map { recovery in
            let key = keys[recovery.id] ?? DayKey.key(for: recovery.day, calendar: calendar)
            guard let night = byDay[key] else { return recovery }
            var filled = recovery
            filled.fellAsleep = night.fellAsleep
            filled.wokeUp = night.wokeUp
            return filled
        }
    }
}
