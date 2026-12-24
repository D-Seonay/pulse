import Foundation
@testable import PulseDomain
import Testing

/// The time of a setting, in minutes since midnight (#268): 24 h in French, the region's clock elsewhere.
@Suite("Time in minutes")
struct PulseClockTests {
    private let american = Locale(identifier: "en_US")
    private let british = Locale(identifier: "en_GB")
    private let french = Locale(identifier: "fr_FR")

    /// The space before « AM » or « PM » varies across ICU versions (narrow no-break space or plain space): we normalize it.
    private func plain(_ text: String) -> String {
        text.replacing("\u{202F}", with: " ").replacing("\u{00A0}", with: " ")
    }

    @Test("in French: 24-hour, two digits for the hour")
    func frenchIs24Hour() {
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: french) == "20:04")
        #expect(PulseClock.text(minutes: 8 * 60, locale: french) == "08:00")
        #expect(PulseClock.text(minutes: 45, locale: french) == "00:45")
    }

    @Test("in French, without a leading zero on the hour when requested")
    func frenchWithoutLeadingZero() {
        #expect(PulseClock.text(minutes: 8 * 60, locale: french, padsFrenchHour: false) == "8:00")
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: french, padsFrenchHour: false) == "20:04")
        #expect(PulseClock.text(minutes: 5, locale: french, padsFrenchHour: false) == "0:05")
    }

    @Test("in the United States: 12-hour with AM and PM")
    func americanIs12Hour() {
        #expect(plain(PulseClock.text(minutes: 20 * 60 + 4, locale: american)) == "8:04 PM")
        #expect(plain(PulseClock.text(minutes: 8 * 60, locale: american)) == "8:00 AM")
        #expect(plain(PulseClock.text(minutes: 45, locale: american)) == "12:45 AM")
        #expect(plain(PulseClock.text(minutes: 8 * 60, locale: american, padsFrenchHour: false)) == "8:00 AM")
    }

    @Test("in the United Kingdom: 24-hour")
    func britishIs24Hour() {
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: british) == "20:04")
    }

    @Test("the clock forced in iOS Settings is followed, and the cached formatter does not mix locales")
    func forcedHourCycleIsFollowed() {
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: Locale(identifier: "en_US@hours=h23")) == "20:04")
        #expect(plain(PulseClock.text(minutes: 20 * 60 + 4, locale: american)) == "8:04 PM")
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: Locale(identifier: "en_GB@hours=h12")) != "20:04")
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: british) == "20:04")
    }

    @Test("minutes outside a day wrap back into the day")
    func wrapsIntoOneDay() {
        #expect(PulseClock.text(minutes: -5, locale: french) == "23:55")
        #expect(PulseClock.text(minutes: 1440 + 80, locale: french) == "01:20")
    }
}
