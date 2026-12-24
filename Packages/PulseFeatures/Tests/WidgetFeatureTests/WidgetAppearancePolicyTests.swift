import PulseDomain
import SwiftUI
import Testing
@testable import WidgetFeature

/// The widget appearance and ink depending on what the system does with them (issue #329).
struct WidgetAppearancePolicyTests {
    /// On the Home Screen in full color, on its background: the appearance chosen in the app.
    @Test func theHomeScreenFollowsTheAppAppearance() {
        let light = WidgetAppearancePolicy.colorScheme(for: .light, isHomeScreen: true, isFullColor: true, showsBackground: true)
        let dark = WidgetAppearancePolicy.colorScheme(for: .dark, isHomeScreen: true, isFullColor: true, showsBackground: true)
        let system = WidgetAppearancePolicy.colorScheme(for: .system, isHomeScreen: true, isFullColor: true, showsBackground: true)
        #expect(light == .light)
        #expect(dark == .dark)
        #expect(system == nil)
    }

    /// StandBy removes the background: forcing light would put black ink on the black of the night.
    @Test func withoutItsBackgroundTheWidgetKeepsTheSystemAppearance() {
        #expect(WidgetAppearancePolicy.colorScheme(for: .light, isHomeScreen: true, isFullColor: true, showsBackground: false) == nil)
    }

    /// Tinted, clear, vibrant: the system recolors everything, the forced appearance no longer applies.
    @Test func tintedOrVibrantWidgetsKeepTheSystemAppearance() {
        #expect(WidgetAppearancePolicy.colorScheme(for: .light, isHomeScreen: true, isFullColor: false, showsBackground: true) == nil)
        #expect(WidgetAppearancePolicy.colorScheme(for: .dark, isHomeScreen: false, isFullColor: true, showsBackground: true) == nil)
    }

    @Test func onlyFullColorIsInColor() {
        #expect(!WidgetAppearancePolicy.isMonochrome(isFullColor: true))
        #expect(WidgetAppearancePolicy.isMonochrome(isFullColor: false))
    }

    /// The Streak gradient ink only on the gradient, in full color.
    @Test func theStreakInkNeedsItsGradient() {
        #expect(WidgetAppearancePolicy.keepsBackgroundInk(isFullColor: true, showsBackground: true))
        #expect(!WidgetAppearancePolicy.keepsBackgroundInk(isFullColor: true, showsBackground: false))
        #expect(!WidgetAppearancePolicy.keepsBackgroundInk(isFullColor: false, showsBackground: true))
    }
}
