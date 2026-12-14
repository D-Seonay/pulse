import Foundation
@testable import ProfileFeature
import PulseDesignSystem
import Testing

/// WCAG 1.4.11 : un point de pesée porte une information, il atteint 3:1 contre le fond et contre la carte, en clair (encre noire
/// sur papier) comme en sombre (encre blanche sur noir, issue #185). Les helpers de
/// contraste du design system sont internes à ses tests : ils sont refaits ici, comme pour les encres de Stats.
private enum Contrast {
    private static func channel(_ value: Double) -> Double {
        value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func luminance(_ red: Double, _ green: Double, _ blue: Double) -> Double {
        0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    static func ink(_ ink: PulseRGBA, opacity: Double, on background: PulseRGBA) -> Double {
        let mixed = luminance(ink.red * opacity + background.red * (1 - opacity),
                              ink.green * opacity + background.green * (1 - opacity),
                              ink.blue * opacity + background.blue * (1 - opacity))
        let paper = luminance(background.red, background.green, background.blue)
        return (max(mixed, paper) + 0.05) / (min(mixed, paper) + 0.05)
    }
}

/// Un fond et l'encre qui s'y pose : le papier en clair, le noir en sombre.
private struct Paper {
    let name: String
    let color: PulseRGBA
    let ink: PulseRGBA

    static let all = [
        Paper(name: "background", color: PulsePalette.backgroundLightRGBA, ink: PulsePalette.inkLightRGBA),
        Paper(name: "surface", color: PulsePalette.surfaceLightRGBA, ink: PulsePalette.inkLightRGBA),
        Paper(name: "dark background", color: PulsePalette.backgroundRGBA, ink: PulsePalette.inkRGBA),
        Paper(name: "dark surface", color: PulsePalette.surfaceRGBA, ink: PulsePalette.inkRGBA)
    ]
}

struct WeightInkContrastTests {
    private let papers = Paper.all

    @Test func weighInAndTrendReachThreeToOne() {
        for paper in papers {
            for (name, opacity) in [("weigh-in", WeightInk.weighInOpacity), ("trend", WeightInk.trendOpacity)] {
                let ratio = Contrast.ink(paper.ink, opacity: opacity, on: paper.color)
                #expect(ratio >= 3, "\(name) on \(paper.name): \(ratio)")
            }
        }
    }

    @Test func weighInsStayLighterThanTheTrend() {
        #expect(WeightInk.weighInOpacity < WeightInk.trendOpacity)
    }
}
