import PulseDomain
import SwiftUI

/// Theme colors: the accent follows the profile theme.
/// Each color has two prints: in light the accent is an almost black ink, in dark a white.
public struct AccentPalette: Equatable, Sendable {
    public let accent: PulseTone
    public let accent2: PulseTone
    public let accentInk: PulseTone
    public let softOpacity: Double

    public init(accent: PulseTone, accent2: PulseTone, accentInk: PulseTone, softOpacity: Double) {
        self.accent = accent
        self.accent2 = accent2
        self.accentInk = accentInk
        self.softOpacity = softOpacity
    }

    /// The accent at low opacity, for badge backgrounds (`--accent-soft`).
    public var soft: Color { Color(accent).opacity(softOpacity) }
}

/// Color tokens of the « Argentique » direction: a black and white print, in two appearances. In light, a warm paper and a
/// black ink, the halftone printed as in a newspaper; in dark, an OLED black and a white ink. Data is expressed through
/// contrast (the more inked, the better) and a dot halftone. A single color in the whole app, the « signal »,
/// reserved for what calls for action: overreaching, risk, error.
///
/// The `…RGBA` are the dark prints, the `…LightRGBA` the light prints; the `Color` values follow the appearance.
public enum PulsePalette {
    /// The ink of hairlines, halftones and markers: black on paper, white on black.
    public static let ink = Color(light: inkLightRGBA, dark: inkRGBA)
    public static let inkRGBA = PulseRGBA(hex: 0xFFFFFF)
    public static let inkLightRGBA = PulseRGBA(hex: 0x0B0B0A)
    /// The drop shadow of cards: a soft shadow on paper, nothing on black.
    public static let cardShadow = Color(light: PulseRGBA(hex: 0x2A2418, opacity: 0.07), dark: PulseRGBA(hex: 0x000000, opacity: 0))

    // Backgrounds
    public static let pageRGBA = PulseRGBA(hex: 0x000000)
    public static let pageLightRGBA = PulseRGBA(hex: 0xEFECE5)
    public static let backgroundRGBA = PulseRGBA(hex: 0x000000)
    public static let backgroundLightRGBA = PulseRGBA(hex: 0xEFECE5)
    public static let surfaceRGBA = PulseRGBA(hex: 0x0E0E0F)
    public static let surfaceLightRGBA = PulseRGBA(hex: 0xFBFAF7)
    public static let surface2RGBA = PulseRGBA(hex: 0x1A1A1C)
    public static let surface2LightRGBA = PulseRGBA(hex: 0xE6E2DA)
    public static let lineRGBA = PulseRGBA(hex: 0xFFFFFF, opacity: 0.09)
    public static let lineLightRGBA = PulseRGBA(hex: 0x0B0B0A, opacity: 0.1)
    /// The pure black of the live session screen (M4 spec §14.2), in both appearances: the session always stays dark.
    public static let liveBackgroundRGBA = PulseRGBA(hex: 0x000000)
    public static let page = Color(light: pageLightRGBA, dark: pageRGBA)
    public static let background = Color(light: backgroundLightRGBA, dark: backgroundRGBA)
    public static let surface = Color(light: surfaceLightRGBA, dark: surfaceRGBA)
    public static let surface2 = Color(light: surface2LightRGBA, dark: surface2RGBA)
    public static let line = Color(light: lineLightRGBA, dark: lineRGBA)
    public static let liveBackground = Color(liveBackgroundRGBA)

    // Text
    public static let textRGBA = PulseRGBA(hex: 0xF4F4F1)
    public static let textLightRGBA = PulseRGBA(hex: 0x111110)
    public static let text2RGBA = PulseRGBA(hex: 0xA2A2A0)
    public static let text2LightRGBA = PulseRGBA(hex: 0x57554F)
    /// Raised from 0x6E6E6C to 0x828280: 4.51:1 on the dark black, surface and surface 2 (WCAG AA for text).
    public static let mutedRGBA = PulseRGBA(hex: 0x828280)
    public static let mutedLightRGBA = PulseRGBA(hex: 0x68655F)
    public static let text = Color(light: textLightRGBA, dark: textRGBA)
    public static let text2 = Color(light: text2LightRGBA, dark: text2RGBA)
    /// Never as text on `surface2` in light (4.50:1, borderline), nor with extra opacity: `text2` instead.
    public static let muted = Color(light: mutedLightRGBA, dark: mutedRGBA)

    // Opal: the halftone slab of the score. A dot halftone is printed on it with the score: black ink on paper in light,
    // silver dots on black in dark.
    public static let opalRGBA = PulseRGBA(hex: 0x0A0A0B)
    public static let opalLightRGBA = PulseRGBA(hex: 0xFBFAF7)
    public static let opalInkRGBA = PulseRGBA(hex: 0xFFFFFF)
    public static let opalInkLightRGBA = PulseRGBA(hex: 0x0B0B0A)
    public static let opalMutedRGBA = PulseRGBA(hex: 0xFFFFFF, opacity: 0.6)
    public static let opalMutedLightRGBA = PulseRGBA(hex: 0x0B0B0A, opacity: 0.58)
    public static let opalLineRGBA = PulseRGBA(hex: 0xFFFFFF, opacity: 0.12)
    public static let opalLineLightRGBA = PulseRGBA(hex: 0x0B0B0A, opacity: 0.12)
    public static let opalOKRGBA = PulseRGBA(hex: 0xFFFFFF)
    public static let opalOKLightRGBA = PulseRGBA(hex: 0x111110)
    public static let opalWarnRGBA = PulseRGBA(hex: 0xC2C2BF)
    public static let opalWarnLightRGBA = PulseRGBA(hex: 0x6D6A64)
    public static let opalBadRGBA = PulseRGBA(hex: 0xFF5B3D)
    public static let opalBadLightRGBA = PulseRGBA(hex: 0xC02B08)
    public static let opal = Color(light: opalLightRGBA, dark: opalRGBA)
    public static let opalInk = Color(light: opalInkLightRGBA, dark: opalInkRGBA)
    public static let opalMuted = Color(light: opalMutedLightRGBA, dark: opalMutedRGBA)
    public static let opalLine = Color(light: opalLineLightRGBA, dark: opalLineRGBA)
    public static let opalOK = Color(light: opalOKLightRGBA, dark: opalOKRGBA)
    public static let opalWarn = Color(light: opalWarnLightRGBA, dark: opalWarnRGBA)
    public static let opalBad = Color(light: opalBadLightRGBA, dark: opalBadRGBA)

    // States: good is solid ink, attention is gray, bad is the signal.
    public static let okRGBA = PulseRGBA(hex: 0xF4F4F1)
    public static let okLightRGBA = PulseRGBA(hex: 0x111110)
    public static let warnRGBA = PulseRGBA(hex: 0xA8A8A5)
    public static let warnLightRGBA = PulseRGBA(hex: 0x6D6A64)
    public static let badRGBA = PulseRGBA(hex: 0xFF4F2E)
    public static let badLightRGBA = PulseRGBA(hex: 0xC02B08)
    /// The run: a cool gray, to tell it apart from strength training without leaving black and white.
    public static let runRGBA = PulseRGBA(hex: 0xC6CCD4)
    public static let runLightRGBA = PulseRGBA(hex: 0x4E5764)
    /// Records: a champagne, barely warm (a dark bronze on paper).
    public static let goldRGBA = PulseRGBA(hex: 0xEDE3CC)
    public static let goldLightRGBA = PulseRGBA(hex: 0x75623A)
    public static let ok = Color(light: okLightRGBA, dark: okRGBA)
    /// Never as text on `surface2` in light (4.17:1), nor as text on its own `warnSoft` background: `text2` instead.
    public static let warn = Color(light: warnLightRGBA, dark: warnRGBA)
    public static let bad = Color(light: badLightRGBA, dark: badRGBA)
    public static let run = Color(light: runLightRGBA, dark: runRGBA)
    public static let gold = Color(light: goldLightRGBA, dark: goldRGBA)
    public static let okSoft = ok.opacity(0.1)
    public static let warnSoft = warn.opacity(0.12)
    public static let badSoft = bad.opacity(0.16)
    public static let runSoft = run.opacity(0.12)
    public static let goldSoft = gold.opacity(0.12)

    /// The only color of the app: what calls for action (overreaching, risk, pain, error, deletion). Same hue as `bad`.
    /// Never to celebrate (records, best streak: `gold`), to decorate, or for a deliberate choice such as a set to failure
    /// or a planned deload: a red that celebrates weakens the one that alerts (issue #331).
    public static let signal = bad

    /// The lit track of a switch in dark: a mid gray, where iOS's white knob is visible (3.85:1) and which stands out from
    /// the dark surfaces (4.5:1 at least). In light, the switch keeps its tint (the ink or the accent).
    public static let switchOnRGBA = mutedRGBA

    // Muscle map
    public static let muscleBodyRGBA = PulseRGBA(hex: 0x19191B)
    public static let muscleBodyLightRGBA = PulseRGBA(hex: 0xE3DFD7)
    public static let muscleOffRGBA = PulseRGBA(hex: 0x2E2E31)
    public static let muscleOffLightRGBA = PulseRGBA(hex: 0xCFCAC0)
    public static let muscleBody = Color(light: muscleBodyLightRGBA, dark: muscleBodyRGBA)
    public static let muscleOff = Color(light: muscleOffLightRGBA, dark: muscleOffRGBA)

    // Hairlines and pale tones: the shared ink opacities, instead of 0.14, 0.16, 0.18 or 0.2 picked screen by screen.
    /// The hairline of an element that does not touch, or of an icon circle: discreet.
    public static let stroke = ink.opacity(0.16)
    /// The hairline of a control (badge, secondary button): one notch sharper than `stroke`.
    public static let strokeStrong = ink.opacity(0.2)
    /// The pale of an unlit dot or of a track (`DotBar`, `DotScale`, `LoadGauge`): `text2` at 45%.
    public static let faint = text2.opacity(0.45)

    /// The theme colors. « Ivoire » (the former amber) is warm: brown-black ink on paper, off-white on black. « Acier » (the
    /// former amethyst) is cool: blue-black ink, bluish white. `accent2` is the gray where the gradient ends, the ink is what
    /// is written on the accent.
    public static func accent(for theme: Theme) -> AccentPalette {
        switch theme {
        case .amber:
            AccentPalette(
                accent: PulseTone(light: PulseRGBA(hex: 0x17140F), dark: PulseRGBA(hex: 0xF3EEE5)),
                accent2: PulseTone(light: PulseRGBA(hex: 0x4D473E), dark: PulseRGBA(hex: 0xB9B1A4)),
                accentInk: PulseTone(light: PulseRGBA(hex: 0xF7F3EC), dark: PulseRGBA(hex: 0x0A0A0A)),
                softOpacity: 0.1
            )
        case .amethyst:
            AccentPalette(
                accent: PulseTone(light: PulseRGBA(hex: 0x0F141B), dark: PulseRGBA(hex: 0xE9EEF4)),
                accent2: PulseTone(light: PulseRGBA(hex: 0x434B56), dark: PulseRGBA(hex: 0x9BA6B3)),
                accentInk: PulseTone(light: PulseRGBA(hex: 0xF2F5F8), dark: PulseRGBA(hex: 0x0A0A0A)),
                softOpacity: 0.1
            )
        }
    }
}

public extension AccentPalette {
    /// The theme gradient, from `accent` to `accent2`: a glint of ink or metal, for what is active.
    func gradient(startPoint: UnitPoint = .leading, endPoint: UnitPoint = .trailing) -> LinearGradient {
        LinearGradient(colors: [Color(accent), Color(accent2)], startPoint: startPoint, endPoint: endPoint)
    }
}

public extension Theme {
    /// The name of the theme in settings: « Ivoire » (`.amber`) or « Acier » (`.amethyst`).
    var title: String {
        switch self {
        case .amber: String(localized: "Ivoire", bundle: .module)
        case .amethyst: String(localized: "Acier", bundle: .module)
        }
    }
}

public extension Appearance {
    /// The appearance forced on the app: `nil` to follow the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    /// The name of the appearance in settings: « Clair », « Sombre » or « Système ».
    var title: String {
        switch self {
        case .system: String(localized: "Système", bundle: .module)
        case .light: String(localized: "Clair", bundle: .module)
        case .dark: String(localized: "Sombre", bundle: .module)
        }
    }
}
