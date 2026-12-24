import SwiftUI

/// The « Argentique » typography: SF Pro to read, SF Mono to label. Large figures are thin, as if engraved on a dial; card
/// values are medium; labels are in spaced mono capitals, as on an instrument.
public enum PulseFont {
    /// A large figure: the score, a timer, a total. Thin, monospaced digits; under 28 pt, `.light` rather than `.thin`, which
    /// is no longer readable in bright sun. Fixed size: for it to follow Dynamic Type, use `pulseScoreFont(size:)`.
    public static func score(size: CGFloat) -> Font {
        .system(size: size, weight: size < 28 ? .light : .thin).monospacedDigit()
    }

    /// A value in a card (« 7 h 12 », « 62 ms »): monospaced digits. Follows the text size.
    public static func value(_ style: Font.TextStyle = .title2, weight: Font.Weight = .medium) -> Font {
        .system(style, weight: weight).monospacedDigit()
    }

    /// A fixed-size value, for a figure that follows the room it is given (the full-screen rest timer) rather than the text
    /// size: monospaced digits, like `value(_:weight:)`.
    public static func value(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }

    /// The title of a screen or of a main card. Follows the text size.
    public static func title(_ style: Font.TextStyle = .title, weight: Font.Weight = .bold) -> Font {
        .system(style, weight: weight)
    }

    /// An instrument label (« RÉCUPÉRATION », « 7 JOURS »): mono, small. To apply with `pulseEyebrow()`.
    public static let eyebrow: Font = .system(.caption2, design: .monospaced, weight: .medium)

    /// The label of a button.
    public static let button: Font = .system(.body, weight: .semibold)
}

public extension View {
    /// `PulseFont.score` that follows Dynamic Type: `size` at the default size, scaled like `style`. Avoids declaring a
    /// `@ScaledMetric` in every view that shows a large figure.
    func pulseScoreFont(size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> some View {
        modifier(ScaledScoreFont(size: size, style: style))
    }

    /// An instrument label: mono, capitals, spaced, gray by default.
    func pulseEyebrow(_ color: Color = PulsePalette.muted) -> some View {
        font(PulseFont.eyebrow)
            .textCase(.uppercase)
            .tracking(1.4)
            .foregroundStyle(color)
    }

    /// A short title (« Musculation », « Poids et corps ») kept whole on one line as the text grows: the accessibility audit
    /// takes a title that its row can squeeze for one that will be cut (#356). At accessibility sizes, where one line could
    /// overflow the card, it wraps instead.
    func pulseShortTitle() -> some View {
        modifier(ShortTitleFit())
    }
}

private struct ShortTitleFit: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
    }
}

private struct ScaledScoreFont: ViewModifier {
    @ScaledMetric private var size: CGFloat

    init(size: CGFloat, style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    func body(content: Content) -> some View {
        content.font(PulseFont.score(size: size))
    }
}
