import Testing

@testable import PulseDesignSystem

/// « 54 ms », « 7 h 12 », « 1 610 » : les nombres en grand, les unités en petit ; les milliers restent ensemble.
@Test func valueUnitTextSplitsNumbersFromUnits() {
    typealias Part = ValueUnitText.Part
    #expect(ValueUnitText.parts("54 ms") == [Part(text: "54", isUnit: false), Part(text: "ms", isUnit: true)])
    #expect(ValueUnitText.parts("7 h 12") == [Part(text: "7", isUnit: false), Part(text: "h", isUnit: true),
                                              Part(text: "12", isUnit: false)])
    #expect(ValueUnitText.parts("1\u{202F}610") == [Part(text: "1\u{202F}610", isUnit: false)])
    #expect(ValueUnitText.parts("0,96") == [Part(text: "0,96", isUnit: false)])
    #expect(ValueUnitText.parts("—") == [Part(text: "—", isUnit: false)])
    #expect(ValueUnitText.parts("").isEmpty)
}
