import SwiftUI

/// La typographie « Argentique » : SF Pro pour lire, SF Mono pour étiqueter. Les grands chiffres sont fins, comme gravés sur un
/// cadran ; les valeurs des cartes sont moyennes ; les étiquettes sont en capitales mono espacées, comme sur un instrument.
public enum PulseFont {
    /// Un grand chiffre : le score, un minuteur, un total. Fin, chiffres à chasse fixe ; sous 28 pt, `.light` plutôt que
    /// `.thin`, qui ne se lit plus en plein soleil. Taille fixe : pour qu'elle suive Dynamic Type, `pulseScoreFont(size:)`.
    public static func score(size: CGFloat) -> Font {
        .system(size: size, weight: size < 28 ? .light : .thin).monospacedDigit()
    }

    /// Une valeur dans une carte (« 7 h 12 », « 62 ms ») : chiffres à chasse fixe. Suit la taille du texte.
    public static func value(_ style: Font.TextStyle = .title2, weight: Font.Weight = .medium) -> Font {
        .system(style, weight: weight).monospacedDigit()
    }

    /// Une valeur à taille fixe, pour un chiffre qui suit la place qu'on lui donne (le minuteur de repos en plein écran) plutôt
    /// que la taille du texte : chiffres à chasse fixe, comme `value(_:weight:)`.
    public static func value(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }

    /// Le titre d'un écran ou d'une carte maîtresse. Suit la taille du texte.
    public static func title(_ style: Font.TextStyle = .title, weight: Font.Weight = .bold) -> Font {
        .system(style, weight: weight)
    }

    /// Une étiquette d'instrument (« RÉCUPÉRATION », « 7 JOURS ») : mono, petite. À poser avec `pulseEyebrow()`.
    public static let eyebrow: Font = .system(.caption2, design: .monospaced, weight: .medium)

    /// Le libellé d'un bouton.
    public static let button: Font = .system(.body, weight: .semibold)
}

public extension View {
    /// `PulseFont.score` qui suit Dynamic Type : `size` à la taille par défaut, mis à l'échelle comme `style`. Évite d'avoir à
    /// déclarer un `@ScaledMetric` dans chaque vue qui affiche un grand chiffre.
    func pulseScoreFont(size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> some View {
        modifier(ScaledScoreFont(size: size, style: style))
    }

    /// Une étiquette d'instrument : mono, capitales, espacée, grise par défaut.
    func pulseEyebrow(_ color: Color = PulsePalette.muted) -> some View {
        font(PulseFont.eyebrow)
            .textCase(.uppercase)
            .tracking(1.4)
            .foregroundStyle(color)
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
