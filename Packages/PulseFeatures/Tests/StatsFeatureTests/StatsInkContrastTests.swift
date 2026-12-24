import Foundation
import PulseDesignSystem
@testable import StatsFeature
import Testing

/// WCAG 1.4.11: a series, a bar or an attendance level that carries information reaches 3:1 against the background and
/// against the card, in both appearances: black ink on paper, white ink on black (issue #185). The contrast helpers
/// are those of the design system, redone here because the design system ones are internal to its tests.
private enum Contrast {
    private static func channel(_ value: Double) -> Double {
        value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func luminance(_ red: Double, _ green: Double, _ blue: Double) -> Double {
        0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    /// The ink at the given opacity, placed on `background`, against `background`.
    static func ink(_ ink: PulseRGBA, opacity: Double, on background: PulseRGBA) -> Double {
        let mixed = luminance(ink.red * opacity + background.red * (1 - opacity),
                              ink.green * opacity + background.green * (1 - opacity),
                              ink.blue * opacity + background.blue * (1 - opacity))
        let paper = luminance(background.red, background.green, background.blue)
        return (max(mixed, paper) + 0.05) / (min(mixed, paper) + 0.05)
    }
}

/// A background and the ink that sits on it: paper in light, black in dark.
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

struct StatsInkContrastTests {
    private let papers = Paper.all

    @Test func informativeInksReachThreeToOne() {
        let inks: [(String, Double)] = [("full", StatsInk.fullOpacity), ("medium", StatsInk.mediumOpacity),
                                        ("light", StatsInk.lightOpacity)]
        for paper in papers {
            for (name, opacity) in inks {
                let ratio = Contrast.ink(paper.ink, opacity: opacity, on: paper.color)
                #expect(ratio >= 3, "\(name) on \(paper.name): \(ratio)")
            }
        }
    }

    @Test func attendanceLevelsThatCarryInformationReachThreeToOne() {
        #expect(StatsInk.attendanceOpacities.count == 5)
        for paper in papers {
            // Level 0 is the grid background, not information: a day without a session reads by its absence of ink.
            for (level, opacity) in StatsInk.attendanceOpacities.enumerated().dropFirst() {
                let ratio = Contrast.ink(paper.ink, opacity: opacity, on: paper.color)
                #expect(ratio >= 3, "level \(level) on \(paper.name): \(ratio)")
            }
        }
    }

    @Test func attendanceLevelsGetDarkerWithTheLoad() {
        let opacities = StatsInk.attendanceOpacities
        #expect(opacities == opacities.sorted() && Set(opacities).count == opacities.count)
        #expect(opacities.last == 1)
    }

    @Test func seriesInksAreDistinct() {
        #expect(StatsInk.fullOpacity > StatsInk.mediumOpacity && StatsInk.mediumOpacity > StatsInk.lightOpacity)
        #expect(StatsInk.fullOpacity - StatsInk.mediumOpacity >= 0.2 && StatsInk.mediumOpacity - StatsInk.lightOpacity >= 0.2)
    }

    /// The optimal ratio band is a background: the zone is stated by the text (« zone optimale de 0,8 à 1,3 ») and by the
    /// axis marks, it carries nothing alone.
    @Test func zoneBandStaysDecorative() {
        #expect(StatsInk.zoneOpacity < StatsInk.lightOpacity)
    }
}
