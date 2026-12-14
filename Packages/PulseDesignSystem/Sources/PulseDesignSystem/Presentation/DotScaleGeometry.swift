/// L'état d'un point d'une `DotScale`.
public enum DotScaleDot: Sendable, Equatable {
    /// Plein, à l'encre : la valeur est allée jusque-là.
    case filled
    /// Pâle : au-delà de la valeur.
    case faint
    /// Le repère, en anneau, dans la partie pâle.
    case ring
    /// Le repère dans la partie pleine, ou sur le point même de la valeur : le point plein garde son anneau autour de lui.
    case filledRing
}

/// La géométrie d'une échelle en rangée de points (`DotScale`) : un point tous les `step` de `range`, pleins jusqu'à la valeur
/// comprise, pâles ensuite, et un repère en anneau. L'âge de forme s'y lit de 20 à 80 ans, un point tous les deux ans.
public enum DotScaleGeometry {
    /// Le nombre de points : les deux bornes comprises.
    public static func count(range: ClosedRange<Int>, step: Int) -> Int {
        (range.upperBound - range.lowerBound) / max(step, 1) + 1
    }

    /// Le point d'une valeur : le plus proche, l'égalité vers le haut (33 ans va au point de 34 ans). Une valeur hors de l'échelle
    /// va à sa borne.
    public static func index(of value: Int, range: ClosedRange<Int>, step: Int) -> Int {
        let step = max(step, 1)
        let offset = min(max(value, range.lowerBound), range.upperBound) - range.lowerBound
        return min((2 * offset + step) / (2 * step), count(range: range, step: step) - 1)
    }

    /// L'état de chaque point. Les points sont pleins du premier jusqu'à celui de `value` compris (le premier seul à la borne
    /// basse, toute la rangée à la borne haute). Le repère `marker` est un anneau, qu'il tombe dans la partie pleine ou dans la
    /// partie pâle ; hors de l'échelle ou absent, il n'y a pas d'anneau. Si la valeur et le repère tombent sur le même point, ce
    /// point est plein avec son anneau autour de lui : les deux se lisent.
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
