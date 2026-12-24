/// The geometry of the load bar (ACWR): where a ratio falls on the bar of the mockup (`.acwr`).
public enum LoadGaugeGeometry {
    /// The bounds of the bar zones, as a fraction of its width: underload, optimal zone, caution, risk.
    public static let zoneBounds: [Double] = [0, 0.20, 0.60, 0.78, 1]

    /// The 7 d / 28 d load ratio at the zone bounds: 0.8 and 1.3 frame the optimal zone, 1.5 opens the risk.
    private static let knots: [(ratio: Double, fraction: Double)] = [
        (0, 0), (0.8, 0.20), (1.3, 0.60), (1.5, 0.78), (2, 1)
    ]

    /// The position of the ratio on the bar, between 0 and 1, piecewise linear. A ratio that is not a number counts as 0.
    public static func fraction(ratio: Double) -> Double {
        guard !ratio.isNaN else { return 0 }
        guard let last = knots.last, ratio < last.ratio else { return 1 }
        guard let upperIndex = knots.firstIndex(where: { ratio < $0.ratio }), upperIndex > 0 else { return 0 }
        let lower = knots[upperIndex - 1]
        let upper = knots[upperIndex]
        let progress = (ratio - lower.ratio) / (upper.ratio - lower.ratio)
        return lower.fraction + progress * (upper.fraction - lower.fraction)
    }
}
