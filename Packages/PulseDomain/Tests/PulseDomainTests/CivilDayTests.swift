import Foundation
import PulseDomain
import Testing

private func calendar(_ identifier: String, _ kind: Calendar.Identifier = .gregorian) -> Calendar {
    var calendar = Calendar(identifier: kind)
    calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
    return calendar
}

/// La clé civile d'un jour est celle du fuseau du calendrier, toujours en grégorien, et se relit à minuit de n'importe quel fuseau.
@Test func theCivilDayKeyFollowsTheTimeZoneNotTheDeviceCalendar() throws {
    let (paris, newYork) = (calendar("Europe/Paris"), calendar("America/New_York"))
    let midnightInParis = try #require(paris.date(from: DateComponents(year: 2026, month: 11, day: 27)))
    #expect(CivilDay.key(for: midnightInParis, calendar: paris) == "2026-11-27")
    #expect(CivilDay.key(for: midnightInParis, calendar: newYork) == "2026-11-26")
    #expect(CivilDay.date(for: "2026-11-27", calendar: newYork) == newYork.date(from: DateComponents(year: 2026, month: 11, day: 27)))
    #expect(CivilDay.date(for: "pas une date", calendar: paris) == nil)
    for kind in [Calendar.Identifier.buddhist, .japanese, .islamicUmmAlQura] {
        let device = calendar("Europe/Paris", kind)
        #expect(CivilDay.key(for: midnightInParis.addingTimeInterval(9 * 3_600), calendar: device) == "2026-11-27")
        #expect(CivilDay.date(for: "2026-11-27", calendar: device) == midnightInParis)
    }
}
