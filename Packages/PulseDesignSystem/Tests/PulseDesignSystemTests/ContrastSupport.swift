import Foundation

@testable import PulseDesignSystem

/// WCAG contrast shared by the palette tests: relative luminance, compositing a translucent color over a background,
/// contrast ratio.
enum Contrast {
    private struct Channels {
        let red: Double
        let green: Double
        let blue: Double
    }

    private static func luminance(_ color: Channels) -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(color.red) + 0.7152 * channel(color.green) + 0.0722 * channel(color.blue)
    }

    /// `color` placed over `backdrop`: the opacity of `color` blends the two, the result is opaque.
    private static func composite(_ color: PulseRGBA, over backdrop: Channels) -> Channels {
        let alpha = color.opacity
        return Channels(
            red: color.red * alpha + backdrop.red * (1 - alpha),
            green: color.green * alpha + backdrop.green * (1 - alpha),
            blue: color.blue * alpha + backdrop.blue * (1 - alpha)
        )
    }

    /// The contrast ratio of `foreground` on `background`. A translucent color is first placed over `backdrop` (by default
    /// black for a background, the background itself for text): for example an `opal` badge at 0.85 on the page.
    static func ratio(_ foreground: PulseRGBA, on background: PulseRGBA, backdrop: PulseRGBA? = nil) -> Double {
        let base = backdrop.map { Channels(red: $0.red, green: $0.green, blue: $0.blue) } ?? Channels(red: 0, green: 0, blue: 0)
        let flatBackground = composite(background, over: base)
        let flatForeground = composite(foreground, over: flatBackground)
        let first = luminance(flatForeground)
        let second = luminance(flatBackground)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }
}
