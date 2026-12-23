@testable import PulseDesignSystem
import Testing

/// The dot row of a scale: 31 dots from 20 to 80 years, one every two years, for the fitness age.
struct DotScaleGeometryTests {
    private func dots(_ value: Int, marker: Int? = nil) -> [DotScaleDot] {
        DotScaleGeometry.dots(filledThrough: value, marker: marker, range: 20...80, step: 2)
    }

    private func filledCount(_ dots: [DotScaleDot]) -> Int {
        dots.prefix { $0 == .filled || $0 == .filledRing }.count
    }

    @Test func theScaleHasOneDotEveryStep() {
        #expect(dots(32).count == 31)
        #expect(DotScaleGeometry.count(range: 20...80, step: 2) == 31)
        #expect(DotScaleGeometry.count(range: 0...10, step: 5) == 3)
        // The markers 20, 40, 60 and 80 years fall on the 1st, 11th, 21st and 31st dots.
        #expect([20, 40, 60, 80].map { DotScaleGeometry.index(of: $0, range: 20...80, step: 2) } == [0, 10, 20, 30])
    }

    @Test func dotsAreFilledUpToTheValueIncluded() {
        let scale = dots(32)
        #expect(scale[0...6].allSatisfy { $0 == .filled })
        #expect(scale[7...].allSatisfy { $0 == .faint })
        #expect(filledCount(scale) == 7)
    }

    @Test func atTheBoundsOnlyTheFirstDotOrTheWholeRowIsFilled() {
        #expect(filledCount(dots(20)) == 1)
        #expect(dots(20)[1...].allSatisfy { $0 == .faint })
        #expect(dots(80).allSatisfy { $0 == .filled })
        // A value outside the scale reads at its bound.
        #expect(dots(12) == dots(20))
        #expect(dots(95) == dots(80))
    }

    @Test func anOddValueGoesToTheNearestDotTiesUp() {
        // 33 years is equidistant from 32 and 34: the 34-year dot.
        #expect(DotScaleGeometry.index(of: 33, range: 20...80, step: 2) == 7)
        #expect(DotScaleGeometry.index(of: 21, range: 20...80, step: 2) == 1)
        #expect(DotScaleGeometry.index(of: 79, range: 20...80, step: 2) == 30)
        #expect(filledCount(dots(33)) == 8)
        // With a step of 5: 22 goes to 20, 23 to 25.
        #expect(DotScaleGeometry.index(of: 22, range: 20...80, step: 5) == 0)
        #expect(DotScaleGeometry.index(of: 23, range: 20...80, step: 5) == 1)
    }

    @Test func theMarkerIsARingInTheFilledPartOrInTheFaintPart() {
        // Fitness age 32, real age 36: the ring is in the pale part.
        let younger = dots(32, marker: 36)
        #expect(younger[8] == .ring)
        #expect(younger.filter { $0 == .ring }.count == 1 && filledCount(younger) == 7)
        // Fitness age 40, real age 36: the ring is in the solid part, which continues after it.
        let older = dots(40, marker: 36)
        #expect(older[8] == .filledRing)
        #expect(older[9] == .filled && older[10] == .filled && older[11] == .faint)
        // An odd real age goes to the nearest dot.
        #expect(dots(32, marker: 37)[9] == .ring)
    }

    @Test func bothOnTheSameDotGiveAFilledDotWithItsRing() {
        let same = dots(36, marker: 36)
        #expect(same[8] == .filledRing)
        #expect(same[7] == .filled && same[9] == .faint)
        // 35 and 36 years fall on the same dot.
        #expect(dots(35, marker: 36) == same)
    }

    @Test func aMarkerOffTheScaleOrMissingLeavesNoRing() {
        for marker in [nil, 17, 19, 81, 84] as [Int?] {
            let scale = dots(32, marker: marker)
            #expect(scale.allSatisfy { $0 == .filled || $0 == .faint }, "anneau pour \(String(describing: marker))")
        }
        // The bounds are on the scale.
        #expect(dots(32, marker: 20)[0] == .filledRing)
        #expect(dots(32, marker: 80)[30] == .ring)
    }
}
