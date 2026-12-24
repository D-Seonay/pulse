import Foundation
import PulseServices
import Testing

/// Serialized: the two UserDefaults tests share a suite and empty it.
@Suite(.serialized)
struct DayActivityLogTests {
    private let suite = "fr.seonay.pulse.tests.day-activity-log"
    private let opened = TestClock.date("2026-11-02T07:00")
    private let notified = TestClock.date("2026-11-02T00:00")

    private func clearSuite() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    @Test func userDefaultsLogRoundTrips() {
        clearSuite()
        defer { clearSuite() }
        let log = UserDefaultsDayActivityLog(suiteName: suite)
        #expect(log.lastOpenedAt() == nil)
        #expect(log.lastNotifiedDay() == nil)

        log.markOpened(at: opened)
        log.markNotified(day: notified)
        #expect(log.lastOpenedAt() == opened)
        #expect(log.lastNotifiedDay() == notified)
        // Another instance on the same suite reads back what was written.
        #expect(UserDefaultsDayActivityLog(suiteName: suite).lastOpenedAt() == opened)
    }

    @Test func userDefaultsLogKeepsItsKeysUnderThePulsePrefix() {
        clearSuite()
        defer { clearSuite() }
        let log = UserDefaultsDayActivityLog(suiteName: suite)
        log.markOpened(at: opened)
        log.markNotified(day: notified)

        let defaults = UserDefaults(suiteName: suite)
        #expect(defaults?.object(forKey: "pulse.lastOpenedAt") as? Date == opened)
        #expect(defaults?.object(forKey: "pulse.lastNotifiedDay") as? Date == notified)
        // The full erase empties the domain: both keys go with it.
        clearSuite()
        #expect(log.lastOpenedAt() == nil)
        #expect(log.lastNotifiedDay() == nil)
    }

    /// The time of the notification planned for later (#199) is read back, on both logs.
    @Test func thePendingMorningScoreDateRoundTrips() {
        clearSuite()
        defer { clearSuite() }
        let logs: [any DayActivityLog] = [UserDefaultsDayActivityLog(suiteName: suite), InMemoryDayActivityLog()]
        for log in logs {
            #expect(log.pendingMorningScoreDate() == nil)
            log.markMorningScorePending(at: opened)
            #expect(log.pendingMorningScoreDate() == opened)
        }
        #expect(UserDefaults(suiteName: suite)?.object(forKey: "pulse.pendingMorningScoreAt") as? Date == opened)
    }

    @Test func inMemoryLogRoundTrips() {
        let log = InMemoryDayActivityLog()
        #expect(log.lastOpenedAt() == nil)
        #expect(log.lastNotifiedDay() == nil)

        log.markOpened(at: opened)
        log.markNotified(day: notified)
        #expect(log.lastOpenedAt() == opened)
        #expect(log.lastNotifiedDay() == notified)
    }
}
