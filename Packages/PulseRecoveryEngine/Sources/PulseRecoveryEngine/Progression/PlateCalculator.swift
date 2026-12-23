import PulseDomain

/// A bar loading: the total load and the plates on one side, from heaviest to lightest.
public struct PlateLoading: Sendable, Equatable {
    public let totalKg: Double
    public let perSide: [Double]

    public init(totalKg: Double, perSide: [Double]) {
        self.totalKg = totalKg
        self.perSide = perSide
    }
}

/// What the calculator returns: the exact loading, or the two feasible loads that bracket the target.
public enum PlateResult: Sendable, Equatable {
    case exact(PlateLoading)
    /// `lower` is missing below the bar alone, `upper` when no plate lets you go past the target.
    case approximate(lower: PlateLoading?, upper: PlateLoading?)
}

/// The plate calculator (spec M4 §8.3): the plates per side for a load, with as few plates as possible. Each available
/// plate is assumed to exist in as many pairs as needed.
public enum PlateCalculator {
    public static func load(targetKg: Double, barKg: Double, availablePlatesKg: [Double]) -> PlateResult {
        load(targetKg: targetKg, barKg: barKg, availablePlatesKg: availablePlatesKg,
             units: PulseUnits(weightUnit: .kg, measurementSystem: .metric))
    }

    /// The same calculation in the displayed unit: in pounds, the target, the bar and the plates are converted (and rounded as
    /// on screen) before the calculation, so that plates in pounds come out right (45 + 2 × 45 = 135 lb). The result comes back in
    /// kilos, exact conversion of pounds: 135 lb make 61.234 9 kg, which read back as « 135 ».
    public static func load(targetKg: Double, barKg: Double, availablePlatesKg: [Double], units: PulseUnits) -> PlateResult {
        let target = units.editableWeight(kilograms: targetKg)
        let barWeight = units.editableWeight(kilograms: barKg)
        let toKilograms = { (value: Double) in units.kilograms(displayed: value) }
        func stored(_ loading: PlateLoading) -> PlateLoading {
            PlateLoading(totalKg: toKilograms(loading.totalKg), perSide: loading.perSide.map(toKilograms))
        }
        switch load(target: target, bar: barWeight, plates: availablePlatesKg.map { units.displayedWeight(kilograms: $0) }) {
        case .exact(let loading): return .exact(stored(loading))
        case let .approximate(lower, upper): return .approximate(lower: lower.map(stored), upper: upper.map(stored))
        }
    }

    /// The calculation, in a single unit (kilos or pounds): `PlateLoading.totalKg` is the load in that unit there.
    private static func load(target: Double, bar barWeight: Double, plates available: [Double]) -> PlateResult {
        let bar = PlateLoading(totalKg: PlateRounding.cents(barWeight), perSide: [])
        guard target > barWeight - 0.001 else { return .approximate(lower: nil, upper: bar) }
        // In hundredths of a unit, to count right with 1.25 or 0.5.
        let plates = Array(Set(available.filter { $0 > 0 }.map(hundredths))).sorted(by: >)
        let side = hundredths((target - barWeight) / 2)
        let limit = side + (plates.first ?? 0)
        let fewest = fewestPlates(upTo: limit, plates: plates)

        func loading(_ sum: Int) -> PlateLoading? {
            guard let perSide = fewest[sum] else { return nil }
            return PlateLoading(totalKg: PlateRounding.cents(barWeight + 2 * value(sum)), perSide: perSide.map(value))
        }

        if let exact = loading(side) { return .exact(exact) }
        let lower = (0..<side).reversed().lazy.compactMap(loading).first
        let upper = limit > side ? (side + 1...limit).lazy.compactMap(loading).first : nil
        return .approximate(lower: lower, upper: upper)
    }

    /// For each per-side sum up to `limit`, the fewest plates that make it (the heaviest first on a tie), or `nil` if it is
    /// infeasible. Classic change-making: the greedy approach fails with 25, 15 and 10.
    private static func fewestPlates(upTo limit: Int, plates: [Int]) -> [[Int]?] {
        var best: [[Int]?] = Array(repeating: nil, count: limit + 1)
        best[0] = []
        guard limit > 0 else { return best }
        for sum in 1...limit {
            for plate in plates where plate <= sum {
                guard let rest = best[sum - plate] else { continue }
                if let current = best[sum], current.count <= rest.count + 1 { continue }
                best[sum] = ([plate] + rest).sorted(by: >)
            }
        }
        return best
    }

    private static func hundredths(_ value: Double) -> Int { Int((value * 100).rounded()) }
    private static func value(_ hundredths: Int) -> Double { Double(hundredths) / 100 }
}
