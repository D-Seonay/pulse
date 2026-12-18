import CoreGraphics

/// Rayons, tailles de cible et espacements. Le rayon dit la hiérarchie : la dalle du score est la plus ronde, les cartes ensuite,
/// les contrôles sont des capsules.
public enum PulseMetrics {
    /// La dalle tramée (`OpalCard`), la pièce maîtresse d'un écran.
    public static let radiusHero: CGFloat = 34
    public static let radius: CGFloat = 26
    public static let radiusSmall: CGFloat = 16
    public static let radiusTiny: CGFloat = 12
    /// Une petite surface dans une carte : la bulle d'une lecture de graphique, une pastille carrée.
    public static let radiusMicro: CGFloat = 8
    /// La plus petite cible touchable (règle d'Apple).
    public static let minTapTarget: CGFloat = 44
    /// Un bouton plein, et la hauteur d'une ligne de série en séance.
    public static let minButtonHeight: CGFloat = 56
    /// Le bouton rond d'un écran plein (le minuteur de repos, le départ d'une course) : il se touche sans viser.
    public static let heroControl: CGFloat = 72
    /// L'opacité d'un contrôle désactivé.
    public static let disabledOpacity: Double = 0.35
    public static let spacing: CGFloat = PulseSpacing.lg
}
