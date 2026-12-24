import Foundation
@testable import PulseServices
import Testing

/// The words that the services module says itself (`PulseFormat` of the design system is not accessible there): the singular
/// up to 1, thousands separated, based on the rounded value as it is said.
struct LiveSessionSpokenTextTests {
    @Test func kilosAgreeInNumberFromTheRoundedValue() {
        #expect(LiveSessionText.kilosSpoken(70) == "70 kilos")
        #expect(LiveSessionText.kilosSpoken(1) == "1 kilo")
        #expect(LiveSessionText.kilosSpoken(1.5) == "1,5 kilo")
        #expect(LiveSessionText.kilosSpoken(2) == "2 kilos")
        #expect(LiveSessionText.kilosSpoken(1.996) == "2 kilos")
        #expect(LiveSessionText.kilosSpoken(1.994) == "1,99 kilo")
    }

    @Test func kilosGroupThousandsWithANonBreakingSpace() {
        #expect(LiveSessionText.kilosSpoken(12_450) == "12\u{202F}450 kilos")
    }

    @Test func repetitionsAgreeInNumber() {
        #expect(LiveSessionText.repetitions(0) == "0 répétition")
        #expect(LiveSessionText.repetitions(1) == "1 répétition")
        #expect(LiveSessionText.repetitions(8) == "8 répétitions")
    }
}
