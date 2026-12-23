import CoreGraphics
import Testing

@testable import PulseDesignSystem

/// The dot halftone bar: the number of filled dots follows the share.
@Test func dotBarFillsItsShare() {
    #expect(DotBar.dotCount(width: 120) == 20)
    #expect(DotBar.dotCount(width: 0) == 0)
    #expect(DotBar.filledCount(fraction: 1, count: 20) == 20)
    #expect(DotBar.filledCount(fraction: 0.5, count: 20) == 10)
    #expect(DotBar.filledCount(fraction: 0, count: 20) == 0)
    // A non-zero value keeps at least one dot.
    #expect(DotBar.filledCount(fraction: 0.01, count: 20) == 1)
    #expect(DotBar.filledCount(fraction: 3, count: 20) == 20)
    #expect(DotBar.filledCount(fraction: .nan, count: 20) == 0)
}
