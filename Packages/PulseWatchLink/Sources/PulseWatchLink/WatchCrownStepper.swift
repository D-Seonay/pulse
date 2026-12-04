import Foundation

/// La valeur que la couronne change sur l'écran de série.
public enum WatchValueField: Sendable, Equatable { case weight, reps, duration }

/// Les pas et les bornes de la couronne (spec V2c §4.3), les mêmes que l'écran de séance de l'iPhone. Les charges entrent et sortent
/// en kilos ; le pas se fait dans l'unité affichée. L'iPhone borne les valeurs reçues avec les mêmes bornes.
public enum WatchCrownStepper {
    static let poundsPerKilogram = 2.204_622_621_848_776  // miroir de `PulseUnits.poundsPerKilogram`
    public static let repsRange = 1...100
    public static let durationRange = 5...600
    static let durationStep = 5

    /// Les valeurs réglables de la série, dans l'ordre de l'écran : la charge (ou le lest, l'assistance), puis les répétitions ou la
    /// durée.
    public static func fields(in set: WatchSet) -> [WatchValueField] {
        [.weight, set.tracksDuration ? .duration : .reps]
    }

    /// La valeur après `steps` crans (négatif vers le bas), bornée. `value` nil : la valeur manque, on part de `start`.
    public static func step(
        _ field: WatchValueField, from value: Double?, steps: Int, in set: WatchSet, unit: WatchWeightUnit = .kg
    ) -> Double {
        let current = value ?? start(field, in: set)
        switch field {
        case .weight:
            switch unit {
            case .kg:
                // Au centième de kilo près : pas de reste binaire d'un pas de 1,25 répété.
                let next = max(0, current + Double(steps) * set.incrementKg)
                return (next * 100).rounded() / 100
            case .lb:
                let pounds = snappedPounds(current * poundsPerKilogram)
                let next = max(0, pounds + Double(steps) * displayedIncrementPounds(set.incrementKg))
                return next / poundsPerKilogram
            }
        case .reps:
            return Double(clamp(Int(current.rounded()) + steps, repsRange))
        case .duration:
            return Double(clamp(Int(current.rounded()) + steps * durationStep, durationRange))
        }
    }

    /// Le point de départ d'une valeur manquante : dernière série validée, sinon 0 (charge) ou le minimum (reps, durée).
    public static func start(_ field: WatchValueField, in set: WatchSet) -> Double {
        switch field {
        case .weight: max(0, set.lastWeightKg ?? 0)
        case .reps: Double(clamp(set.lastReps ?? repsRange.lowerBound, repsRange))
        case .duration: Double(clamp(set.lastDurationSeconds ?? durationRange.lowerBound, durationRange))
        }
    }

    /// Vrai quand la série a toutes ses valeurs (même règle que `LiveSet.hasValuesToValidate`) : une charge pour un exercice à charge
    /// externe (le lest et l'assistance restent facultatifs), et des répétitions, ou une durée pour un exercice chronométré.
    public static func canValidate(weightKg: Double?, reps: Int?, durationSeconds: Int?, in set: WatchSet) -> Bool {
        if set.load == .external, weightKg == nil { return false }
        return set.tracksDuration ? durationSeconds != nil : reps != nil
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    // MARK: - Livres (formules de `PulseUnits`, copiées : le paquet n'a aucune dépendance)

    /// Miroir de `PulseUnits.displayedIncrement` : au quart de livre près, jamais sous 0,25 lb.
    static func displayedIncrementPounds(_ kilograms: Double) -> Double {
        max(0.25, (kilograms * poundsPerKilogram / 0.25).rounded() * 0.25)
    }

    /// Miroir de `PulseUnits.snappedWeight` en livres : au quart quand la valeur tombe à un vingtième d'un quart, au dixième sinon.
    static func snappedPounds(_ value: Double) -> Double {
        guard value.isFinite else { return value }
        let twentieths = (value * 20).rounded()
        if twentieths.truncatingRemainder(dividingBy: 5) == 0 { return twentieths / 20 }
        return (value * 10).rounded() / 10
    }
}
