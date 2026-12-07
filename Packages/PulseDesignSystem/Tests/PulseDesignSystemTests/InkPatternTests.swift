import CoreGraphics
import PulseDomain
import SwiftUI
import Testing

@testable import PulseDesignSystem

/// Les phases de sommeil se distinguent par leur motif, sans couleur : quatre motifs différents pour les quatre phases, le
/// temps sans phase à l'encre pâle.
@Test func sleepStagesHaveDistinctInkPatterns() {
    #expect(SleepStage.deep.inkPattern == .solid)
    #expect(SleepStage.core.inkPattern == .dots)
    #expect(SleepStage.rem.inkPattern == .hatch)
    #expect(SleepStage.awake.inkPattern == .outline)
    #expect(SleepStage.asleepUnspecified.inkPattern == .faded && SleepStage.inBed.inkPattern == .faded)
    #expect(Set([SleepStage.deep, .core, .rem, .awake, .asleepUnspecified].map(\.inkPattern)).count == 5)
}

/// WCAG 1.4.11 : l'encre pâle du temps sans phase atteint 3:1 sur le papier et la carte en clair, sur le noir et la carte
/// sombre en sombre. Les autres motifs sont tracés à l'encre pleine.
@Test func fadedInkReachesThreeToOne() {
    let light = PulseRGBA(hex: 0x0B0B0A, opacity: InkPattern.fadedOpacity)
    let dark = PulseRGBA(hex: 0xFFFFFF, opacity: InkPattern.fadedOpacity)
    #expect(PulsePalette.inkLightRGBA == PulseRGBA(hex: 0x0B0B0A) && PulsePalette.inkRGBA == PulseRGBA(hex: 0xFFFFFF))
    for paper in [PulsePalette.backgroundLightRGBA, PulsePalette.surfaceLightRGBA] {
        let ratio = Contrast.ratio(light, on: paper)
        #expect(ratio >= 3, "clair : \(ratio)")
    }
    for black in [PulsePalette.backgroundRGBA, PulsePalette.surfaceRGBA] {
        let ratio = Contrast.ratio(dark, on: black)
        #expect(ratio >= 3, "sombre : \(ratio)")
    }
}

/// La trame et les hachures partent du coin du rectangle : le même dessin pour la même taille, où que soit la surface.
@Test func patternsAreAnchoredToTheirRect() {
    let size = CGSize(width: 40, height: 20)
    let origin = CGRect(origin: .zero, size: size)
    let moved = CGRect(origin: CGPoint(x: 16, y: 8), size: size)
    #expect(!InkPattern.dotsPath(in: origin).isEmpty && !InkPattern.hatchPath(in: origin).isEmpty)
    func isShifted(_ path: Path, from reference: Path) -> Bool {
        let rect = path.boundingRect, expected = reference.boundingRect.offsetBy(dx: 16, dy: 8)
        return abs(rect.minX - expected.minX) < 0.001 && abs(rect.minY - expected.minY) < 0.001
            && abs(rect.width - expected.width) < 0.001 && abs(rect.height - expected.height) < 0.001
    }
    #expect(isShifted(InkPattern.dotsPath(in: moved), from: InkPattern.dotsPath(in: origin)))
    #expect(isShifted(InkPattern.hatchPath(in: moved), from: InkPattern.hatchPath(in: origin)))
    #expect(InkPattern.hatchPath(in: .zero).isEmpty)
}

/// Les hachures couvrent tout le rectangle, d'un bord à l'autre.
@Test func hatchCoversTheWholeRect() {
    let bounds = InkPattern.hatchPath(in: CGRect(x: 0, y: 0, width: 60, height: 14)).boundingRect
    #expect(bounds.minX <= 0 && bounds.maxX >= 60 && bounds.minY == 0 && bounds.maxY == 14)
}

/// La barre partagée : les parts se suivent dans l'ordre, séparées d'un intervalle, et remplissent la largeur.
@Test func sharedBarSplitsItsWidthByWeight() {
    let frames = InkPatternBarGeometry.frames(weights: [90, 250, 110, 0], width: 300)
    #expect(frames[3].width == 0)
    let available = 300 - 2 * InkPatternBarGeometry.gap
    #expect(abs(frames[0].width - available * 0.2) < 0.001)
    #expect(frames[1].minX == frames[0].width + InkPatternBarGeometry.gap)
    #expect(abs(frames[2].minX + frames[2].width - 300) < 0.001)
}

/// Une part présente mais minuscule (2 min d'éveil) garde une largeur visible ; rien ne se dessine sans poids ni largeur.
@Test func sharedBarKeepsAThinSliceVisible() {
    let frames = InkPatternBarGeometry.frames(weights: [90, 250, 110, 2], width: 300)
    #expect(frames[3].width == 4)
    #expect(abs(frames[3].minX + frames[3].width - 300) < 0.001)
    #expect(InkPatternBarGeometry.frames(weights: [0, 0], width: 300).allSatisfy { $0.width == 0 })
    #expect(InkPatternBarGeometry.frames(weights: [1, .nan], width: 0).allSatisfy { $0.width == 0 })
}
