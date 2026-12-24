import Foundation
@testable import ProfileFeature
import PulseDesignSystem
import Testing

/// WCAG 1.4.11: a weigh-in point carries information, so it reaches 3:1 against the background and against the card, in light
/// (black ink on paper) and in dark (white ink on black, issue #185). The design system contrast helpers are internal to its
/// tests: they are redone here, as for the Stats inks.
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

/// A background and the ink on it: paper in light, black in dark.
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
