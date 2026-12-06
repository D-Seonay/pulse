import Foundation
import PulseServices
import Testing

/// Le jour civil d'un rappel (#216).
struct ReminderDayTests {
    private func calendar(_ zone: String, _ identifier: Calendar.Identifier = .gregorian) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    /// Un rappel planifié à Paris pour le 20 novembre, touché à New York : la prise est datée du 20, plus du 19.
    @Test func aReminderKeepsItsCivilDayInAnotherTimeZone() throws {
        let paris = calendar("Europe/Paris")
        let newYork = calendar("America/New_York")
        let day = try #require(paris.date(from: DateComponents(year: 2026, month: 11, day: 20)))
        let key = ReminderDay.key(for: day, calendar: paris)
        #expect(key == "2026-11-20")
        let read = try #require(ReminderDay.day(key: key, legacyTimestamp: day.timeIntervalSince1970, calendar: newYork))
        #expect(newYork.dateComponents([.year, .month, .day, .hour], from: read) == DateComponents(year: 2026, month: 11, day: 20, hour: 0))
        // L'ancien chemin, l'instant absolu, tombait la veille à New York.
        #expect(newYork.component(.day, from: newYork.startOfDay(for: day)) == 19)
        // Dans le même fuseau, le jour relu est celui qui a été écrit.
        #expect(ReminderDay.day(key: key, legacyTimestamp: nil, calendar: paris) == day)
    }

    /// Un rappel planifié par une version d'avant n'a que l'instant absolu : il se relit comme avant.
    @Test func aReminderWithoutKeyFallsBackToItsTimestamp() {
        let day = Date(timeIntervalSince1970: 1_795_000_000)
        #expect(ReminderDay.day(key: nil, legacyTimestamp: day.timeIntervalSince1970, calendar: calendar("Europe/Paris")) == day)
        #expect(ReminderDay.day(key: "illisible", legacyTimestamp: day.timeIntervalSince1970, calendar: calendar("Europe/Paris")) == day)
        #expect(ReminderDay.day(key: nil, legacyTimestamp: nil, calendar: calendar("Europe/Paris")) == nil)
        #expect(ReminderDay.day(forKey: "2026-13-40", calendar: calendar("Europe/Paris")) == nil)
    }

    /// Un iPhone réglé sur le calendrier bouddhiste écrit et relit la même clé grégorienne.
    @Test func theKeyIsGregorianWhateverTheCalendar() throws {
        let buddhist = calendar("Asia/Bangkok", .buddhist)
        let gregorian = calendar("Asia/Bangkok")
        let day = try #require(gregorian.date(from: DateComponents(year: 2026, month: 11, day: 20)))
        #expect(ReminderDay.key(for: day, calendar: buddhist) == "2026-11-20")
        #expect(ReminderDay.day(forKey: "2026-11-20", calendar: buddhist) == day)
    }
}
