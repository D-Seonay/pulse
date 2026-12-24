import CoreGraphics
import SwiftUI

/// The geometry of the dial: a 240° arc open at the bottom, from 8 o'clock (bottom left) to 4 o'clock (bottom right)
/// through the top. SwiftUI angles: 0° at 3 o'clock, clockwise.
public enum GaugeGeometry {
    public static let startDegrees = 150.0
    public static let sweepDegrees = 240.0

    /// The category thresholds (40 / 65 / 90) as a fraction of the arc.
    public static let thresholdFractions: [Double] = [0.40, 0.65, 0.90]

    /// The angle of the score, clamped to 0…100. A non-finite score counts as 0.
    public static func angle(for score: Double) -> Angle {
        .degrees(startDegrees + sweepDegrees * fraction(for: score))
    }

    /// The marker point on the arc drawn with `lineWidth` in `rect`: the inscribed circle, at the radius of the center line.
    public static func point(for score: Double, in rect: CGRect, lineWidth: CGFloat) -> CGPoint {
        let radius = max(0, min(rect.width, rect.height) / 2 - lineWidth / 2)
        let radians = angle(for: score).radians
        return CGPoint(x: rect.midX + radius * cos(radians), y: rect.midY + radius * sin(radians))
    }

    /// The share of the arc covered by the score, between 0 and 1.
    static func fraction(for score: Double) -> Double {
        guard score.isFinite else { return 0 }
        return min(max(score, 0), 100) / 100
    }
}
