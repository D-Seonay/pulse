import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// An sRGB color as components, comparable and testable without going through `Color`.
public struct PulseRGBA: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let opacity: Double

    public init(hex: UInt32, opacity: Double = 1) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
        self.opacity = opacity
    }
}

public extension Color {
    init(_ rgba: PulseRGBA) {
        self.init(.sRGB, red: rgba.red, green: rgba.green, blue: rgba.blue, opacity: rgba.opacity)
    }
}

/// A color with two prints: one for the light appearance, one for the dark.
public struct PulseTone: Equatable, Sendable {
    public let light: PulseRGBA
    public let dark: PulseRGBA

    public init(light: PulseRGBA, dark: PulseRGBA) {
        self.light = light
        self.dark = dark
    }
}

public extension Color {
    /// A color that follows the appearance: `light` in light, `dark` in dark. Resolved by SwiftUI, including in a `Canvas`
    /// and in widgets.
    init(light: PulseRGBA, dark: PulseRGBA) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { traits in
            let rgba = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: rgba.red, green: rgba.green, blue: rgba.blue, alpha: rgba.opacity)
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgba = isDark ? dark : light
            return NSColor(srgbRed: rgba.red, green: rgba.green, blue: rgba.blue, alpha: rgba.opacity)
        })
        #endif
    }

    init(_ tone: PulseTone) {
        self.init(light: tone.light, dark: tone.dark)
    }
}
