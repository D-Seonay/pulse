import PulseDomain
import SwiftUI
import Testing
@testable import WidgetFeature

/// L'apparence et l'encre des widgets selon ce que le système en fait (issue #329).
struct WidgetAppearancePolicyTests {
    /// Sur l'écran d'accueil en couleur pleine, sur son fond : l'apparence choisie dans l'app.
    @Test func theHomeScreenFollowsTheAppAppearance() {
        let light = WidgetAppearancePolicy.colorScheme(for: .light, isHomeScreen: true, isFullColor: true, showsBackground: true)
        let dark = WidgetAppearancePolicy.colorScheme(for: .dark, isHomeScreen: true, isFullColor: true, showsBackground: true)
        let system = WidgetAppearancePolicy.colorScheme(for: .system, isHomeScreen: true, isFullColor: true, showsBackground: true)
        #expect(light == .light)
        #expect(dark == .dark)
        #expect(system == nil)
    }

    /// StandBy retire le fond : imposer le clair poserait l'encre noire sur le noir de la veille.
    @Test func withoutItsBackgroundTheWidgetKeepsTheSystemAppearance() {
        #expect(WidgetAppearancePolicy.colorScheme(for: .light, isHomeScreen: true, isFullColor: true, showsBackground: false) == nil)
    }

    /// Teinté, transparent, vibrant : le système recolore tout, l'apparence imposée n'a plus lieu d'être.
    @Test func tintedOrVibrantWidgetsKeepTheSystemAppearance() {
        #expect(WidgetAppearancePolicy.colorScheme(for: .light, isHomeScreen: true, isFullColor: false, showsBackground: true) == nil)
        #expect(WidgetAppearancePolicy.colorScheme(for: .dark, isHomeScreen: false, isFullColor: true, showsBackground: true) == nil)
    }

    @Test func onlyFullColorIsInColor() {
        #expect(!WidgetAppearancePolicy.isMonochrome(isFullColor: true))
        #expect(WidgetAppearancePolicy.isMonochrome(isFullColor: false))
    }

    /// L'encre du dégradé de Série seulement sur le dégradé, en couleur pleine.
    @Test func theStreakInkNeedsItsGradient() {
        #expect(WidgetAppearancePolicy.keepsBackgroundInk(isFullColor: true, showsBackground: true))
        #expect(!WidgetAppearancePolicy.keepsBackgroundInk(isFullColor: true, showsBackground: false))
        #expect(!WidgetAppearancePolicy.keepsBackgroundInk(isFullColor: false, showsBackground: true))
    }
}
