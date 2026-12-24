@testable import LiveSessionFeature
import Testing

/// The RPE boxes per set: out of `LiveSessionTextTests`, which touches the SwiftLint length limit.
@Suite struct RPEPickerOptionsTests {
    /// On the main thread: `RPEPicker.options` is isolated there, and reading it elsewhere crashes the test process.
    @MainActor @Test func nineValuesThenClearWithTheirIdentifiers() {
        // Nine values then « — », with the identifiers that the UI tests touch.
        #expect(RPEPicker.options.count == 10)
        #expect(RPEPicker.options[3].identifier == "live.rpe.7,5")
        #expect(RPEPicker.options.last?.value == .clear)
        #expect(RPEPicker.options.last?.identifier == "live.rpe.clear")
    }
}
