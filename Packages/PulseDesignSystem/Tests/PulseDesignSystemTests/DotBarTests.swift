import CoreGraphics
import Testing

@testable import PulseDesignSystem

/// La barre en trame de points : le nombre de points pleins suit la part.
@Test func dotBarFillsItsShare() {
    #expect(DotBar.dotCount(width: 120) == 20)
    #expect(DotBar.dotCount(width: 0) == 0)
    #expect(DotBar.filledCount(fraction: 1, count: 20) == 20)
    #expect(DotBar.filledCount(fraction: 0.5, count: 20) == 10)
    #expect(DotBar.filledCount(fraction: 0, count: 20) == 0)
    // Une valeur non nulle garde au moins un point.
    #expect(DotBar.filledCount(fraction: 0.01, count: 20) == 1)
    #expect(DotBar.filledCount(fraction: 3, count: 20) == 20)
    #expect(DotBar.filledCount(fraction: .nan, count: 20) == 0)
}
