import PulseDomain

extension TrainingLevel {
    /// Incréments de charge par défaut, en kg, pour le haut et le bas du corps.
    public var defaultIncrementsKg: (upper: Double, lower: Double) {
        switch self {
        case .beginner, .intermediate: (upper: 2.5, lower: 5)
        case .advanced: (upper: 1.25, lower: 2.5)
        }
    }

    /// Les mêmes incréments dans l'unité du profil, en kilos : en livres, 5 et 10 lb (2,5 et 5 lb pour un niveau avancé), pour
    /// que la progression ajoute des livres rondes.
    public func defaultIncrementsKg(in unit: WeightUnit) -> (upper: Double, lower: Double) {
        WeightUnitDefaults.incrementsKg(advanced: self == .advanced, in: unit)
    }
}
