/// How a load is set: by pairs of plates on a bar, or by step on a machine.
public enum WeightRounding: Sendable, Equatable, Codable {
    case plates(barKg: Double, smallestPlateKg: Double)
    case increment
}

public enum PlateRounding {
    /// The tolerated gap between a stored load and the feasible load it stands for: half a hundredth of a kilo, plus the
    /// floating-point margin. `floorLoad` and `nearestLoad` return hundredths of a kilo, and a load in pounds does not land
    /// on a hundredth (150 lb make 68.0389 kg, stored 68.04): without this margin, the next increase goes past 155 lb by a gram
    /// and jumps to 160 lb (issue #196). Half a hundredth of a kilo stays far below the smallest load step.
    static let storedLoadTolerance = 0.005 + 1e-9

    /// Next load: the previous one plus the increment, rounded up to the feasible load.
    /// On a bar, the smallest `barre + 2 × n × plus petit disque` that reaches the target, within half a hundredth of a kilo
    /// (`storedLoadTolerance`), returned exact and not to the hundredth; elsewhere, the target as is.
    public static func nextLoad(after weightKg: Double, increment: Double, rounding: WeightRounding) -> Double {
        let target = weightKg + increment
        guard case .plates(let barKg, let smallestPlateKg) = rounding, smallestPlateKg > 0 else { return target }
        let pairs = max(0, ((target - barKg - storedLoadTolerance) / (2 * smallestPlateKg)).rounded(.up))
        return barKg + 2 * pairs * smallestPlateKg
    }

    /// Feasible load just below `weightKg`, to the hundredth: on a bar, the largest `barre + 2 × n × plus petit disque`
    /// that does not exceed it (never less than the bar); elsewhere, the multiple of the increment just below, or the
    /// load as is without an increment. A load half a hundredth of a kilo below a feasible load counts as it
    /// (`storedLoadTolerance`).
    public static func floorLoad(_ weightKg: Double, increment: Double, rounding: WeightRounding) -> Double {
        switch rounding {
        case .plates(let barKg, let smallestPlateKg) where smallestPlateKg > 0:
            let pairs = max(0, ((weightKg - barKg + storedLoadTolerance) / (2 * smallestPlateKg)).rounded(.down))
            return cents(barKg + 2 * pairs * smallestPlateKg)
        default:
            guard increment > 0 else { return cents(weightKg) }
            return cents(((weightKg + storedLoadTolerance) / increment).rounded(.down) * increment)
        }
    }

    /// Feasible load nearest to `weightKg`, to the hundredth: same rule as `floorLoad`, rounded to the nearest.
    public static func nearestLoad(_ weightKg: Double, increment: Double, rounding: WeightRounding) -> Double {
        switch rounding {
        case .plates(let barKg, let smallestPlateKg) where smallestPlateKg > 0:
            let pairs = max(0, ((weightKg - barKg) / (2 * smallestPlateKg)).rounded())
            return cents(barKg + 2 * pairs * smallestPlateKg)
        default:
            guard increment > 0 else { return cents(weightKg) }
            return cents((weightKg / increment).rounded() * increment)
        }
    }

    /// A load to the hundredth, so that 0.6 × 50 gives exactly 30.
    static func cents(_ weightKg: Double) -> Double {
        (weightKg * 100).rounded() / 100
    }
}
