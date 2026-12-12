@testable import StatsFeature
import Testing

/// Les chiffres qui montent sur les pages du bilan : chaque nombre monte, dans la forme de la valeur finale.
struct YearCountUpTests {
    @Test func theEndIsTheWrittenValue() {
        for value in ["412,3 t", "142", "7 h 40", "+17,5 kg", "1\u{202F}610 kg", "—", ""] {
            #expect(YearCountUp.partial(value, progress: 1) == value)
            #expect(YearCountUp.partial(value, progress: 1.4) == value)
        }
    }

    @Test func theStartIsZeroInTheSameShape() {
        #expect(YearCountUp.partial("412,3 t", progress: 0) == "0,0 t")
        #expect(YearCountUp.partial("142", progress: 0) == "0")
        #expect(YearCountUp.partial("+17,5 kg", progress: -1) == "+0,0 kg")
        #expect(YearCountUp.partial("12 semaines", progress: 0) == "0 semaines")
    }

    @Test func everyNumberClimbsAndRoundsDown() {
        #expect(YearCountUp.partial("142", progress: 0.5) == "71")
        #expect(YearCountUp.partial("142", progress: 0.999) == "141")
        #expect(YearCountUp.partial("412,3 t", progress: 0.5) == "206,1 t")
        #expect(YearCountUp.partial("7 h 40", progress: 0.5) == "3 h 20")
        #expect(YearCountUp.partial("100,5 kg", progress: 0.1) == "10,0 kg")
    }

    @Test func thousandsKeepTheirSeparator() {
        #expect(YearCountUp.partial("1\u{202F}610 kg", progress: 0.5) == "805 kg")
        #expect(YearCountUp.partial("12\u{202F}400 kg", progress: 0.5) == "6\u{202F}200 kg")
        #expect(YearCountUp.partial("909,000 lb", progress: 0.5) == "454,500 lb")
        #expect(YearCountUp.partial("1,250.5 mi", progress: 0.5) == "625.2 mi")
        #expect(YearCountUp.partial("2 400 km", progress: 0.5) == "1 200 km")
    }

    @Test func aTextWithoutDigitsDoesNotMove() {
        #expect(YearCountUp.partial("—", progress: 0.3) == "—")
        #expect(YearCountUp.partial("62 → 58", progress: 0.5) == "31 → 29")
    }
}
