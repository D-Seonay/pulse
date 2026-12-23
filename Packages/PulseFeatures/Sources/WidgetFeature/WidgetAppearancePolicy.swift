import PulseDesignSystem
import PulseDomain
import SwiftUI

/// What a widget becomes depending on what the system does with it: Home Screen in full color, tinted or clear
/// (`widgetRenderingMode` accented), Lock Screen and StandBy at night (vibrant), StandBy by day (full color, but without
/// the container background).
public enum WidgetAppearancePolicy {
    /// The appearance to force on the widget: the one chosen in the app (issue #185), on the Home Screen in full color, set on
    /// its background. Otherwise `nil`, and the system keeps its own: without a background (StandBy), the forced light ink would
    /// land on the previous night's black; tinted or vibrant, the system recolors everything from opacity or luminance.
    public static func colorScheme(
        for appearance: Appearance,
        isHomeScreen: Bool,
        isFullColor: Bool,
        showsBackground: Bool
    ) -> ColorScheme? {
        guard isHomeScreen, isFullColor, showsBackground else { return nil }
        return appearance.colorScheme
    }

    /// True when the widget must be drawn in monochrome (`pulseMonochrome`): any rendering mode other than full color.
    public static func isMonochrome(isFullColor: Bool) -> Bool {
        !isFullColor
    }

    /// True when a widget set on a colored background (the Streak gradient) can keep that background's ink: in full color,
    /// background shown. Without a background or tinted, this ink (black in dark) would land on black: the system foreground
    /// replaces it.
    public static func keepsBackgroundInk(isFullColor: Bool, showsBackground: Bool) -> Bool {
        isFullColor && showsBackground
    }
}
