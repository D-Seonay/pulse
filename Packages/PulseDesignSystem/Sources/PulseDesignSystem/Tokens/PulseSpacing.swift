import CoreGraphics

/// The spacing scale: 2, 4, 8, 12, 16, 24. A `spacing:` or a `.padding(` takes one of these values rather than a number
/// picked by eye (6, 10, 14…), so that two neighboring screens breathe the same. To migrate as screens are touched.
public enum PulseSpacing {
    /// 2: between a figure and its unit, between two lines of the same block.
    public static let xxs: CGFloat = 2
    /// 4: between a title and its subtitle.
    public static let xs: CGFloat = 4
    /// 8: between two elements of a row, between two badges.
    public static let sm: CGFloat = 8
    /// 12: between the blocks of a card.
    public static let md: CGFloat = 12
    /// 16: the margin of a card and the gap between two cards (`PulseMetrics.spacing`).
    public static let lg: CGFloat = 16
    /// 24: between two sections of a screen.
    public static let xl: CGFloat = 24
}
