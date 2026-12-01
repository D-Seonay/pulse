import PulseDomain

/// Un chargement de barre : la charge totale et les disques d'un côté, du plus lourd au plus léger.
public struct PlateLoading: Sendable, Equatable {
    public let totalKg: Double
    public let perSide: [Double]

    public init(totalKg: Double, perSide: [Double]) {
        self.totalKg = totalKg
        self.perSide = perSide
    }
}

/// Ce que le calculateur rend : le chargement exact, ou les deux charges faisables qui encadrent la cible.
public enum PlateResult: Sendable, Equatable {
    case exact(PlateLoading)
    /// `lower` manque sous la barre seule, `upper` quand aucun disque ne permet de dépasser la cible.
    case approximate(lower: PlateLoading?, upper: PlateLoading?)
}

/// Le calculateur de disques (spec M4 §8.3) : les disques par côté pour une charge, avec le moins de disques possible. Chaque
/// disque disponible est supposé exister en autant de paires qu'il faut.
public enum PlateCalculator {
    public static func load(targetKg: Double, barKg: Double, availablePlatesKg: [Double]) -> PlateResult {
        load(targetKg: targetKg, barKg: barKg, availablePlatesKg: availablePlatesKg,
             units: PulseUnits(weightUnit: .kg, measurementSystem: .metric))
    }

    /// Le même calcul dans l'unité affichée : en livres, la cible, la barre et les disques sont convertis (et arrondis comme
    /// à l'écran) avant le calcul, pour que des disques en livres tombent juste (45 + 2 × 45 = 135 lb). Le résultat revient en
    /// kilos, conversion exacte des livres : 135 lb font 61,234 9 kg, qui se relisent « 135 ».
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

    /// Le calcul, dans une seule unité (kilos ou livres) : `PlateLoading.totalKg` y vaut la charge dans cette unité.
    private static func load(target: Double, bar barWeight: Double, plates available: [Double]) -> PlateResult {
        let bar = PlateLoading(totalKg: PlateRounding.cents(barWeight), perSide: [])
        guard target > barWeight - 0.001 else { return .approximate(lower: nil, upper: bar) }
        // En centièmes d'unité, pour compter juste avec 1,25 ou 0,5.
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

    /// Pour chaque somme par côté jusqu'à `limit`, les disques les moins nombreux qui la font (les plus lourds d'abord en cas
    /// d'égalité), ou `nil` si elle est infaisable. Rendu de monnaie classique : le glouton se trompe avec 25, 15 et 10.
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
