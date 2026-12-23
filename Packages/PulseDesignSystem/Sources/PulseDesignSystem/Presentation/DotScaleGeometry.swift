/// The state of a dot of a `DotScale`.
public enum DotScaleDot: Sendable, Equatable {
    /// Filled, in ink: the value went up to here.
    case filled
    /// Faint: beyond the value.
    case faint
    /// The marker, as a ring, in the faint part.
    case ring
    /// The marker in the filled part, or on the very dot of the value: the filled dot keeps its ring around it.
    case filledRing
}

/// The geometry of a row-of-dots scale (`DotScale`): a dot every `step` of `range`, filled up to the value included,
/// faint after, and a marker as a ring. The fitness age reads on it from 20 to 80 years, a dot every two years.
public enum DotScaleGeometry {
    /// The number of dots: both bounds included.
    public static func count(range: ClosedRange<Int>, step: Int) -> Int {
        (range.upperBound - range.lowerBound) / max(step, 1) + 1
    }

    /// The dot of a value: the nearest one, a tie going up (33 years goes to the 34 dot). A value outside the scale
    /// goes to its bound.
    public static func index(of value: Int, range: ClosedRange<Int>, step: Int) -> Int {
        let step = max(step, 1)
        let offset = min(max(value, range.lowerBound), range.upperBound) - range.lowerBound
        return min((2 * offset + step) / (2 * step), count(range: range, step: step) - 1)
    }

    /// The state of each dot. Dots are filled from the first one up to that of `value` included (only the first at the low
    /// bound, the whole row at the high bound). The `marker` is a ring, whether it falls in the filled or the faint part;
    /// outside the scale or absent, there is no ring. If the value and the marker fall on the same dot, that dot is filled
    /// with its ring around it: both can be read.
    public static func dots(filledThrough value: Int, marker: Int?, range: ClosedRange<Int>, step: Int) -> [DotScaleDot] {
        let last = index(of: value, range: range, step: step)
        let ring = marker.flatMap { range.contains($0) ? index(of: $0, range: range, step: step) : nil }
        return (0..<count(range: range, step: step)).map { index in
            let filled = index <= last
            if index == ring { return filled ? .filledRing : .ring }
            return filled ? .filled : .faint
        }
    }
}
