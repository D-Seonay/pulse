import Foundation
@testable import PulseDomain
import Testing

/// L'heure d'un réglage, en minutes depuis minuit (#268) : 24 h en français, l'horloge de la région ailleurs.
@Suite("Heure en minutes")
struct PulseClockTests {
    private let american = Locale(identifier: "en_US")
    private let british = Locale(identifier: "en_GB")
    private let french = Locale(identifier: "fr_FR")

    /// L'espace avant « AM » ou « PM » change selon les versions d'ICU (espace fine insécable ou espace) : on la normalise.
    private func plain(_ text: String) -> String {
        text.replacing("\u{202F}", with: " ").replacing("\u{00A0}", with: " ")
    }

    @Test("en français : 24 h, deux chiffres pour l'heure")
    func frenchIs24Hour() {
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: french) == "20:04")
        #expect(PulseClock.text(minutes: 8 * 60, locale: french) == "08:00")
        #expect(PulseClock.text(minutes: 45, locale: french) == "00:45")
    }

    @Test("en français, sans zéro devant l'heure quand on le demande")
    func frenchWithoutLeadingZero() {
        #expect(PulseClock.text(minutes: 8 * 60, locale: french, padsFrenchHour: false) == "8:00")
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: french, padsFrenchHour: false) == "20:04")
        #expect(PulseClock.text(minutes: 5, locale: french, padsFrenchHour: false) == "0:05")
    }

    @Test("aux États-Unis : 12 h avec AM et PM")
    func americanIs12Hour() {
        #expect(plain(PulseClock.text(minutes: 20 * 60 + 4, locale: american)) == "8:04 PM")
        #expect(plain(PulseClock.text(minutes: 8 * 60, locale: american)) == "8:00 AM")
        #expect(plain(PulseClock.text(minutes: 45, locale: american)) == "12:45 AM")
        #expect(plain(PulseClock.text(minutes: 8 * 60, locale: american, padsFrenchHour: false)) == "8:00 AM")
    }

    @Test("au Royaume-Uni : 24 h")
    func britishIs24Hour() {
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: british) == "20:04")
    }

    @Test("l'horloge forcée dans Réglages iOS est suivie, et le formateur gardé ne mélange pas les locales")
    func forcedHourCycleIsFollowed() {
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: Locale(identifier: "en_US@hours=h23")) == "20:04")
        #expect(plain(PulseClock.text(minutes: 20 * 60 + 4, locale: american)) == "8:04 PM")
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: Locale(identifier: "en_GB@hours=h12")) != "20:04")
        #expect(PulseClock.text(minutes: 20 * 60 + 4, locale: british) == "20:04")
    }

    @Test("les minutes hors d'une journée reviennent dans la journée")
    func wrapsIntoOneDay() {
        #expect(PulseClock.text(minutes: -5, locale: french) == "23:55")
        #expect(PulseClock.text(minutes: 1440 + 80, locale: french) == "01:20")
    }
}
