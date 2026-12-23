import CoreGraphics

/// The geometry of a sparkline: the values, with gaps, converted into points in a rectangle.
public enum SparklineGeometry {
    /// One point per value, `nil` for a gap. x is spread from `minX + inset` to `maxX − inset` (a single value: `midX`).
    /// y puts the maximum at `minY + inset` and the minimum at `maxY − inset`; values that are all equal sit at `midY`.
    /// A non-finite value counts as a gap.
    public static func points(values: [Double?], in rect: CGRect, inset: CGFloat) -> [CGPoint?] {
        let finite = values.map { value in value.flatMap { $0.isFinite ? $0 : nil } }
        let present = finite.compactMap { $0 }
        guard let low = present.min(), let high = present.max() else { return finite.map { _ in nil } }
        let left = rect.minX + inset
        let span = max(0, rect.width - 2 * inset)
        let top = rect.minY + inset
        let height = max(0, rect.height - 2 * inset)
        return finite.enumerated().map { index, value in
            guard let value else { return nil }
            let x = finite.count == 1 ? rect.midX : left + span * CGFloat(index) / CGFloat(finite.count - 1)
            let y = high == low ? rect.midY : top + height * CGFloat((high - value) / (high - low))
            return CGPoint(x: x, y: y)
        }
    }
}
