import Foundation
import PulseDomain

/// Ce que le calculateur de disques montre pour un exercice (issue #153) : sa barre, le poids de chaque barre et les disques.
public struct BarSetup: Sendable, Equatable {
    public var bar: BarType
    public var barWeightsKg: [BarType: Double]
    public var platesKg: [Double]

    public init(bar: BarType, barWeightsKg: [BarType: Double], platesKg: [Double]) {
        self.bar = bar
        self.barWeightsKg = barWeightsKg
        self.platesKg = platesKg
    }

    /// Le poids de la barre de l'exercice.
    public var barKg: Double {
        weight(of: bar)
    }

    /// Le poids d'une barre ; son poids usuel s'il manque.
    public func weight(of bar: BarType) -> Double {
        barWeightsKg[bar] ?? bar.defaultWeightKg
    }
}
