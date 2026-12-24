// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain

/// Paris calendar and ready-made nights for the Night screen tests.
enum NightFixtures {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// The samples of a night that ends on the given day: 23:00 → 07:00, 90 min of deep sleep at 01:00.
    static func samples(wakingOn year: Int, _ month: Int, _ day: Int, now: Date) -> [CachedHealthSample] {
        let wake = date(year, month, day)
        let bedtime = calendar.date(byAdding: .hour, value: -1, to: wake)!
        let deepStart = calendar.date(byAdding: .hour, value: 1, to: wake)!
        let deepEnd = deepStart.addingTimeInterval(90 * 60)
        let wakeUp = calendar.date(byAdding: .hour, value: 7, to: wake)!
        return [CachedHealthSample(kind: .sleep, start: bedtime, end: deepStart, sleepStage: .core, fetchedAt: now),
                CachedHealthSample(kind: .sleep, start: deepStart, end: deepEnd, sleepStage: .deep, fetchedAt: now),
                CachedHealthSample(kind: .sleep, start: deepEnd, end: wakeUp, sleepStage: .core, fetchedAt: now)]
    }

    /// The night of November 19 to 20: 23:10 → 06:50, 450 min including 90 deep, 60 REM, 300 light, 10 awake.
    static func typicalNight(awakenings: Int = 1, hasStages: Bool = true, unspecified: Int = 0) -> NightSleep {
        NightSleep(day: date(2026, 11, 20), fellAsleep: date(2026, 11, 19, 23, 10), wokeUp: date(2026, 11, 20, 6, 50),
                   segments: [], otherBlocks: [], asleepMinutes: 450, deepMinutes: hasStages ? 90 : 0,
                   coreMinutes: hasStages ? 300 : 0, remMinutes: hasStages ? 60 : 0,
                   unspecifiedMinutes: hasStages ? unspecified : 450, awakeMinutes: 10, awakenings: awakenings,
                   hasStages: hasStages)
    }
}
// swiftlint:enable force_unwrapping
