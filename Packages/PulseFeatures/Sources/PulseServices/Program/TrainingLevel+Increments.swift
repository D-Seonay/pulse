import PulseDomain

extension TrainingLevel {
    /// Default load increments, in kg, for the upper and lower body.
    public var defaultIncrementsKg: (upper: Double, lower: Double) {
        switch self {
        case .beginner, .intermediate: (upper: 2.5, lower: 5)
        case .advanced: (upper: 1.25, lower: 2.5)
        }
    }

    /// The same increments in the profile's unit, in kilos: in pounds, 5 and 10 lb (2.5 and 5 lb for an advanced level), so
    /// that progression adds round pounds.
    public func defaultIncrementsKg(in unit: WeightUnit) -> (upper: Double, lower: Double) {
        WeightUnitDefaults.incrementsKg(advanced: self == .advanced, in: unit)
    }
}
