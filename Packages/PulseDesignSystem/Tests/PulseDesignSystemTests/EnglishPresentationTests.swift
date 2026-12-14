import Foundation
import PulseDomain
import PulseLocaleTesting
import Testing

@testable import PulseDesignSystem

/// La version anglaise (#95) : nombres, pourcentages, durées et phrases dites en anglais, région États-Unis.
@Suite("Présentation en anglais")
struct EnglishPresentationTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        return calendar
    }()
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .us, locale: AppLanguage.english)
    private let kilograms = PulseUnits(weightUnit: .kg, measurementSystem: .metric, locale: AppLanguage.english)

    @Test("nombres : point décimal, virgule des milliers, pourcentage collé")
    func numbers() {
        AppLanguage.inEnglish {
            #expect(PulseFormat.decimal(62.5, maxFractionDigits: 1) == "62.5")
            #expect(PulseFormat.grouped(1_250, maxFractionDigits: 0) == "1,250")
            #expect(PulseFormat.grouped(12_450.5, maxFractionDigits: 1) == "12,450.5")
            #expect(PulseFormat.signedPercent(3) == "+3%")
            #expect(PulseFormat.signedPercent(-18) == "\u{2212}18%")
        }
    }

    @Test("durées affichées")
    func durations() {
        AppLanguage.inEnglish {
            #expect(PulseFormat.duration(minutes: 45) == "45 min")
            #expect(PulseFormat.duration(minutes: 480) == "8h")
            #expect(PulseFormat.duration(minutes: 425) == "7h 05m")
        }
    }

    @Test("poids dits : kilograms, pounds, singulier pour 1 seulement")
    func spokenWeights() {
        AppLanguage.inEnglish {
            #expect(PulseSpoken.kilos(80, units: kilograms) == "80 kilograms")
            #expect(PulseSpoken.kilos(62.5, units: kilograms) == "62.5 kilograms")
            #expect(PulseSpoken.kilos(1, units: kilograms) == "1 kilogram")
            #expect(PulseSpoken.displayedWeight(135, units: pounds) == "135 pounds")
            #expect(PulseSpoken.displayedWeight(1.25, units: pounds) == "1.25 pounds")
            #expect(PulseSpoken.weightUnitName(units: pounds) == "pounds")
        }
    }

    @Test("répétitions et décomptes : 1 rep, 2 reps, 0 reps")
    func spokenCounts() {
        AppLanguage.inEnglish {
            #expect(PulseSpoken.repetitions(1) == "1 rep")
            #expect(PulseSpoken.repetitions(2) == "2 reps")
            #expect(PulseSpoken.repetitions(0) == "0 reps")
            #expect(PulseSpoken.count(0, singular: "set", plural: "sets") == "0 sets")
            #expect(PulseSpoken.outOf(9, 12) == "9 of 12")
        }
    }

    @Test("distances, durées et allures dites")
    func spokenRunning() {
        AppLanguage.inEnglish {
            #expect(PulseSpoken.kilometres(8.2, units: kilograms) == "8.2 kilometers")
            #expect(PulseSpoken.kilometres(1, units: kilograms) == "1 kilometer")
            #expect(PulseSpoken.kilometres(8.42, units: pounds) == "5.2 miles")
            #expect(PulseSpoken.duration(seconds: 45) == "45 seconds")
            #expect(PulseSpoken.duration(seconds: 90) == "1 minute 30")
            #expect(PulseSpoken.duration(seconds: 7_500) == "2 hours 5 minutes")
            #expect(PulseSpoken.pace(secondsPerKilometer: 329, units: kilograms) == "5 minutes 29 per kilometer")
            #expect(PulseSpoken.pace(secondsPerKilometer: 329, units: pounds) == "8 minutes 49 per mile")
            #expect(PulseSpoken.paceRange(fastest: 370, slowest: 400, units: kilograms)
                == "6 minutes 10 to 6 minutes 40 per kilometer")
        }
    }

    @Test("dates dites : le mois avant le jour")
    func spokenDates() throws {
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 12)))
        AppLanguage.inEnglish {
            #expect(PulseSpoken.date(date, calendar: calendar) == "October 28")
            #expect(PulseSpoken.weekday(date, calendar: calendar) == "Wednesday")
        }
    }

    @Test("heures affichées : 12 heures aux États-Unis, 24 heures en français")
    func times() throws {
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 23, minute: 10)))
        #expect(PulseDateText.time(date, calendar: calendar, locale: AppLanguage.english) == "11:10\u{202F}PM")
        #expect(PulseDateText.time(date, calendar: calendar, locale: AppLanguage.french) == "23:10")
    }

    @Test("noms d'apparence : System, Light, Dark")
    func appearanceTitles() {
        AppLanguage.inEnglish {
            #expect(Appearance.allCases.map(\.title) == ["System", "Light", "Dark"])
        }
    }
}
