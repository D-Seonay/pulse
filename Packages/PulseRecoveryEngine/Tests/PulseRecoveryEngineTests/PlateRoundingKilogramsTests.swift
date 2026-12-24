@testable import PulseRecoveryEngine
import Testing

/// Nothing changes in kilograms (issue #196): over a grid of bars, plates, steps and loads at the hundredth of a kilogram,
/// the half-hundredth tolerance returns exactly what the old calculation returned, written here without tolerance.
struct PlateRoundingKilogramsTests {
    private static let plates = [0.25, 0.5, 1.0, 1.25]
    private static let increments = Array(stride(from: 0.5, through: 5, by: 0.5))
    /// From 20 to 300 kg, by hundredths.
    private static let loads = (2_000...30_000).map { Double($0) / 100 }

    private static func cents(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    private static func formerNextLoad(after weight: Double, increment: Double, bar: Double, plate: Double) -> Double {
        let pairs = max(0, ((weight + increment - bar) / (2 * plate) - 1e-9).rounded(.up))
        return bar + 2 * pairs * plate
    }

    private static func formerFloorLoad(_ weight: Double, bar: Double, plate: Double) -> Double {
        let pairs = max(0, ((weight - bar) / (2 * plate) + 1e-9).rounded(.down))
        return cents(bar + 2 * pairs * plate)
    }

    private static func formerFloorLoad(_ weight: Double, increment: Double) -> Double {
        cents((weight / increment + 1e-9).rounded(.down) * increment)
    }

    @Test(arguments: [10.0, 15, 20, 25])
    func plateLoadsAreTheSameAsBefore(bar: Double) {
        var differences: [String] = []
        for plate in Self.plates {
            let rounding = WeightRounding.plates(barKg: bar, smallestPlateKg: plate)
            for load in Self.loads {
                let floor = PlateRounding.floorLoad(load, increment: 2.5, rounding: rounding)
                if floor != Self.formerFloorLoad(load, bar: bar, plate: plate) {
                    differences.append("floorLoad(\(load)), disque \(plate) : \(floor)")
                }
                for increment in Self.increments {
                    let next = PlateRounding.nextLoad(after: load, increment: increment, rounding: rounding)
                    if next != Self.formerNextLoad(after: load, increment: increment, bar: bar, plate: plate) {
                        differences.append("nextLoad(\(load) + \(increment)), disque \(plate) : \(next)")
                    }
                }
            }
        }
        #expect(differences.isEmpty, "\(differences.count) differences, including \(differences.prefix(5))")
    }

    @Test func incrementLoadsAreTheSameAsBefore() {
        var differences: [String] = []
        for increment in Self.increments {
            for load in Self.loads {
                let floor = PlateRounding.floorLoad(load, increment: increment, rounding: .increment)
                if floor != Self.formerFloorLoad(load, increment: increment) {
                    differences.append("floorLoad(\(load)), pas \(increment) : \(floor)")
                }
            }
        }
        #expect(differences.isEmpty, "\(differences.count) differences, including \(differences.prefix(5))")
    }
}
