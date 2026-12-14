@testable import PulseDesignSystem
import Testing

/// La rangée de points d'une échelle : 31 points de 20 à 80 ans, un tous les deux ans, pour l'âge de forme.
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
        // Les repères 20, 40, 60 et 80 ans tombent sur les 1er, 11e, 21e et 31e points.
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
        // Une valeur hors de l'échelle se lit à sa borne.
        #expect(dots(12) == dots(20))
        #expect(dots(95) == dots(80))
    }

    @Test func anOddValueGoesToTheNearestDotTiesUp() {
        // 33 ans est à égale distance de 32 et de 34 : le point de 34 ans.
        #expect(DotScaleGeometry.index(of: 33, range: 20...80, step: 2) == 7)
        #expect(DotScaleGeometry.index(of: 21, range: 20...80, step: 2) == 1)
        #expect(DotScaleGeometry.index(of: 79, range: 20...80, step: 2) == 30)
        #expect(filledCount(dots(33)) == 8)
        // Avec un pas de 5 : 22 va à 20, 23 à 25.
        #expect(DotScaleGeometry.index(of: 22, range: 20...80, step: 5) == 0)
        #expect(DotScaleGeometry.index(of: 23, range: 20...80, step: 5) == 1)
    }

    @Test func theMarkerIsARingInTheFilledPartOrInTheFaintPart() {
        // Âge de forme 32 ans, âge réel 36 ans : l'anneau est dans la partie pâle.
        let younger = dots(32, marker: 36)
        #expect(younger[8] == .ring)
        #expect(younger.filter { $0 == .ring }.count == 1 && filledCount(younger) == 7)
        // Âge de forme 40 ans, âge réel 36 ans : l'anneau est dans la partie pleine, qui continue après lui.
        let older = dots(40, marker: 36)
        #expect(older[8] == .filledRing)
        #expect(older[9] == .filled && older[10] == .filled && older[11] == .faint)
        // Un âge réel impair va au point le plus proche.
        #expect(dots(32, marker: 37)[9] == .ring)
    }

    @Test func bothOnTheSameDotGiveAFilledDotWithItsRing() {
        let same = dots(36, marker: 36)
        #expect(same[8] == .filledRing)
        #expect(same[7] == .filled && same[9] == .faint)
        // 35 et 36 ans tombent sur le même point.
        #expect(dots(35, marker: 36) == same)
    }

    @Test func aMarkerOffTheScaleOrMissingLeavesNoRing() {
        for marker in [nil, 17, 19, 81, 84] as [Int?] {
            let scale = dots(32, marker: marker)
            #expect(scale.allSatisfy { $0 == .filled || $0 == .faint }, "anneau pour \(String(describing: marker))")
        }
        // Les bornes sont sur l'échelle.
        #expect(dots(32, marker: 20)[0] == .filledRing)
        #expect(dots(32, marker: 80)[30] == .ring)
    }
}
