import Foundation
import PulseServices
import Testing

/// The civil day of a reminder (#216).
struct ReminderDayTests {
    private func calendar(_ zone: String, _ identifier: Calendar.Identifier = .gregorian) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    /// A reminder planned in Paris for November 20, touched in New York: the intake is dated the 20th, no longer the 19th.
    @Test func aReminderKeepsItsCivilDayInAnotherTimeZone() throws {
        let paris = calendar("Europe/Paris")
        let newYork = calendar("America/New_York")
        let day = try #require(paris.date(from: DateComponents(year: 2026, month: 11, day: 20)))
        let key = ReminderDay.key(for: day, calendar: paris)
        #expect(key == "2026-11-20")
        let read = try #require(ReminderDay.day(key: key, legacyTimestamp: day.timeIntervalSince1970, calendar: newYork))
        #expect(newYork.dateComponents([.year, .month, .day, .hour], from: read) == DateComponents(year: 2026, month: 11, day: 20, hour: 0))
        // The old path, the absolute instant, fell on the day before in New York.
        #expect(newYork.component(.day, from: newYork.startOfDay(for: day)) == 19)
        // In the same time zone, the day read back is the one that was written.
        #expect(ReminderDay.day(key: key, legacyTimestamp: nil, calendar: paris) == day)
    }

    /// A reminder planned by an earlier version has only the absolute instant: it is read back as before.
    @Test func aReminderWithoutKeyFallsBackToItsTimestamp() {
        let day = Date(timeIntervalSince1970: 1_795_000_000)
        #expect(ReminderDay.day(key: nil, legacyTimestamp: day.timeIntervalSince1970, calendar: calendar("Europe/Paris")) == day)
        #expect(ReminderDay.day(key: "illisible", legacyTimestamp: day.timeIntervalSince1970, calendar: calendar("Europe/Paris")) == day)
        #expect(ReminderDay.day(key: nil, legacyTimestamp: nil, calendar: calendar("Europe/Paris")) == nil)
        #expect(ReminderDay.day(forKey: "2026-13-40", calendar: calendar("Europe/Paris")) == nil)
    }

    /// An iPhone set to the Buddhist calendar writes and reads back the same Gregorian key.
    @Test func theKeyIsGregorianWhateverTheCalendar() throws {
        let buddhist = calendar("Asia/Bangkok", .buddhist)
        let gregorian = calendar("Asia/Bangkok")
        let day = try #require(gregorian.date(from: DateComponents(year: 2026, month: 11, day: 20)))
        #expect(ReminderDay.key(for: day, calendar: buddhist) == "2026-11-20")
        #expect(ReminderDay.day(forKey: "2026-11-20", calendar: buddhist) == day)
    }
}
