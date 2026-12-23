import Foundation
import PulseDomain

/// What the plate calculator shows for an exercise (issue #153): its bar, the weight of each bar and the plates.
public struct BarSetup: Sendable, Equatable {
    public var bar: BarType
    public var barWeightsKg: [BarType: Double]
    public var platesKg: [Double]

    public init(bar: BarType, barWeightsKg: [BarType: Double], platesKg: [Double]) {
        self.bar = bar
        self.barWeightsKg = barWeightsKg
        self.platesKg = platesKg
    }

    /// The weight of the exercise's bar.
    public var barKg: Double {
        weight(of: bar)
    }

    /// The weight of a bar; its usual weight if missing.
    public func weight(of bar: BarType) -> Double {
        barWeightsKg[bar] ?? bar.defaultWeightKg
    }
}
