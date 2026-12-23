import CoreGraphics

/// Radii, target sizes and spacing. The radius tells the hierarchy: the score slab is the roundest, then the cards, and
/// controls are capsules.
public enum PulseMetrics {
    /// The halftone slab (`OpalCard`), the centerpiece of a screen.
    public static let radiusHero: CGFloat = 34
    public static let radius: CGFloat = 26
    public static let radiusSmall: CGFloat = 16
    public static let radiusTiny: CGFloat = 12
    /// A small surface inside a card: the bubble of a chart reading, a square badge.
    public static let radiusMicro: CGFloat = 8
    /// The smallest tappable target (Apple's rule).
    public static let minTapTarget: CGFloat = 44
    /// A solid button, and the height of a set row in a session.
    public static let minButtonHeight: CGFloat = 56
    /// The round button of a full screen (the rest timer, the start of a run): it can be tapped without aiming.
    public static let heroControl: CGFloat = 72
    /// The opacity of a disabled control.
    public static let disabledOpacity: Double = 0.35
    public static let spacing: CGFloat = PulseSpacing.lg
}
