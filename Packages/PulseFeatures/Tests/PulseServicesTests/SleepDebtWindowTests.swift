import Foundation
import PulseDomain
import PulseServices
import Testing

/// The 7-night sleep debt (#117), read from the nights of the Night screen and the bedtime reminder.
struct SleepDebtWindowTests {
    private let calendar = TestClock.calendar

    private func night(_ day: String, asleep: Int) -> NightSleep {
        let wake = TestClock.date("\(day)T07:00")
        return NightSleep(day: TestClock.date("\(day)T00:00"), fellAsleep: wake.addingTimeInterval(-Double(asleep) * 60), wokeUp: wake,
                          segments: [], otherBlocks: [], asleepMinutes: asleep, deepMinutes: 0, coreMinutes: 0, remMinutes: 0,
                          unspecifiedMinutes: asleep, awakeMinutes: 0, awakenings: 0, hasStages: false)
    }

    /// Three nights of 5 h 30, then one of 8 h: 150 min × (6 + 5 + 4) / 7 of debt.
    @Test func threeShortNightsThenAGoodOne() {
        let nights = [night("2026-11-20", asleep: 480), night("2026-11-19", asleep: 330), night("2026-11-18", asleep: 330),
                      night("2026-11-17", asleep: 330)]
        let debt = SleepDebtWindow.minutes(endingAt: TestClock.date("2026-11-20T00:00"), nights: nights, goalMinutes: 480,
                                           calendar: calendar)
        #expect(debt == 321)
    }

    @Test func nightsBeyondSevenDaysAreIgnored() {
        let nights = [night("2026-11-20", asleep: 480), night("2026-11-13", asleep: 0)]
        #expect(SleepDebtWindow.minutes(endingAt: TestClock.date("2026-11-20T00:00"), nights: nights, goalMinutes: 480,
                                        calendar: calendar) == 0)
    }

    /// An incomplete night (under 3 h recorded, #197) counts as an unknown night: left out of the debt within the week, and no debt
    /// at all when it is the last one.
    @Test func anIncompleteNightIsLeftOut() {
        let week = [night("2026-11-20", asleep: 480), night("2026-11-19", asleep: 20)]
        #expect(SleepDebtWindow.minutes(endingAt: TestClock.date("2026-11-20T00:00"), nights: week, goalMinutes: 480,
                                        calendar: calendar) == 0)
        let lastNight = [night("2026-11-20", asleep: 20), night("2026-11-19", asleep: 330)]
        #expect(SleepDebtWindow.minutes(endingAt: TestClock.date("2026-11-20T00:00"), nights: lastNight, goalMinutes: 480,
                                        calendar: calendar) == nil)
    }

    @Test func unknownEndingNightGivesNoDebt() {
        let nights = [night("2026-11-19", asleep: 300)]
        #expect(SleepDebtWindow.minutes(endingAt: TestClock.date("2026-11-20T00:00"), nights: nights, goalMinutes: 480,
                                        calendar: calendar) == nil)
    }
}
