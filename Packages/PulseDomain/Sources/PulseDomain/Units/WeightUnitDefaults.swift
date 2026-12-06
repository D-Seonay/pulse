import Foundation

/// Les réglages de matériel d'une unité de poids : barres, disques disponibles et incréments par défaut. Tout reste stocké en
/// kilos ; les valeurs en livres sont des livres rondes converties exactement en kilos (45 lb → 20,411 7 kg), pour que l'écran
/// relise « 45 » et que le calcul des disques tombe juste.
///
/// En livres, les valeurs du matériel américain courant : barre olympique 45 lb, barre femme 35 lb, barre EZ 25 lb (les barres EZ
/// vendues en livres pèsent de 15 à 25 lb), trap bar 55 lb (de 45 à 60 lb, 55 lb est l'équivalent le plus proche des 25 kg),
/// disques 45, 35, 25, 10, 5 et 2,5 lb, incréments de 5 lb (haut du corps) et 10 lb (bas du corps), ou 2,5 et 5 lb pour un
/// niveau avancé, comme en kilos.
public enum WeightUnitDefaults {
    /// Les poids des barres, dans l'unité donnée (kilos ou livres).
    public static func barWeight(_ bar: BarType, in unit: WeightUnit) -> Double {
        switch unit {
        case .kg: bar.defaultWeightKg
        case .lb:
            switch bar {
            case .olympic: 45
            case .women: 35
            case .ez: 25
            case .trap: 55
            }
        }
    }

    /// Les disques disponibles par défaut, du plus lourd au plus léger, dans l'unité donnée.
    public static func plates(in unit: WeightUnit) -> [Double] {
        switch unit {
        case .kg: [25, 20, 15, 10, 5, 2.5, 1.25]
        case .lb: [45, 35, 25, 10, 5, 2.5]
        }
    }

    /// L'incrément par défaut d'un exercice du catalogue (en kilos) pour l'unité donnée, en kilos. En livres, le pas rond
    /// équivalent, comme pour les réglages du profil : 1,25 kg → 2,5 lb, 2,5 kg → 5 lb, 5 kg → 10 lb (deux livres par kilo),
    /// converti exactement en kilos. Sans cela, un pas de 2,5 kg se lirait « +5,5 lb ».
    public static func catalogIncrementKg(_ kilograms: Double, in unit: WeightUnit) -> Double {
        switch unit {
        case .kg: kilograms
        case .lb: PulseUnits(weightUnit: .lb).kilograms(displayed: kilograms * 2)
        }
    }

    /// Les couples d'incréments par défaut (haut, bas du corps) que proposent les niveaux, dans l'unité donnée : débutant et
    /// intermédiaire, puis avancé.
    public static func incrementPairs(in unit: WeightUnit) -> [(upper: Double, lower: Double)] {
        switch unit {
        case .kg: [(upper: 2.5, lower: 5), (upper: 1.25, lower: 2.5)]
        case .lb: [(upper: 5, lower: 10), (upper: 2.5, lower: 5)]
        }
    }

    /// Les incréments par défaut (haut, bas du corps) d'un niveau, en kilos, pour l'unité donnée : le couple fin pour un niveau
    /// avancé. En livres, des livres rondes converties en kilos (5 et 10 lb, ou 2,5 et 5 lb).
    public static func incrementsKg(advanced: Bool, in unit: WeightUnit) -> (upper: Double, lower: Double) {
        let pair = incrementPairs(in: unit)[advanced ? 1 : 0]
        return (upper: kilograms(pair.upper, unit: unit), lower: kilograms(pair.lower, unit: unit))
    }

    /// Un profil neuf (brouillon de l'onboarding) prend l'unité de poids de la région et le matériel par défaut de cette unité
    /// (issue #195) : aux États-Unis, des livres, une barre de 45 lb, des disques et des incréments en livres. À n'appeler que
    /// sur un profil qui vient d'être créé : un profil existant garde son réglage.
    public static func applyRegionDefaults(to profile: inout UserProfile, measurementSystem: Locale.MeasurementSystem) {
        switchUnit(of: &profile, to: .regionDefault(for: measurementSystem))
    }

    /// Change l'unité de poids du profil. Les barres, les disques et les incréments encore égaux aux valeurs par défaut de
    /// l'ancienne unité prennent celles de la nouvelle ; une valeur réglée à la main reste telle quelle. Chaque groupe est jugé
    /// à part : des disques personnalisés n'empêchent pas les barres par défaut de changer.
    public static func switchUnit(of profile: inout UserProfile, to unit: WeightUnit) {
        let old = profile.weightUnit
        profile.weightUnit = unit
        guard old != unit else { return }
        swapDefaults(of: &profile, from: old, to: unit)
    }

    /// Un profil déjà en livres (l'ancien choix kg / lb de l'onboarding, novembre 2026) dont le matériel est resté aux valeurs
    /// par défaut en kilos : il prend celles en livres, comme s'il venait de changer d'unité. Sans effet en kilos, ou une fois
    /// fait (le matériel ne vaut plus les valeurs en kilos). Rend vrai si le profil a changé.
    @discardableResult
    public static func adoptPoundDefaultsIfNeeded(_ profile: inout UserProfile) -> Bool {
        guard profile.weightUnit == .lb else { return false }
        let before = profile
        swapDefaults(of: &profile, from: .kg, to: .lb)
        return profile != before
    }

    private static func swapDefaults(of profile: inout UserProfile, from old: WeightUnit, to unit: WeightUnit) {
        for bar in BarType.allCases where matches(profile.barWeightKg(for: bar), barWeight(bar, in: old), unit: old) {
            profile.setBarWeightKg(kilograms(barWeight(bar, in: unit), unit: unit), for: bar)
        }
        let defaultPlates = plates(in: old)
        let current = profile.availablePlatesKg.sorted(by: >)
        if current.count == defaultPlates.count, zip(current, defaultPlates).allSatisfy({ matches($0, $1, unit: old) }) {
            profile.availablePlatesKg = plates(in: unit).map { kilograms($0, unit: unit) }
        }
        let pairs = incrementPairs(in: old)
        if let index = pairs.firstIndex(where: {
            matches(profile.upperIncrementKg, $0.upper, unit: old) && matches(profile.lowerIncrementKg, $0.lower, unit: old)
        }) {
            let next = incrementPairs(in: unit)[index]
            profile.upperIncrementKg = kilograms(next.upper, unit: unit)
            profile.lowerIncrementKg = kilograms(next.lower, unit: unit)
        }
    }

    /// Une valeur de l'unité donnée, en kilos.
    static func kilograms(_ value: Double, unit: WeightUnit) -> Double {
        PulseUnits(weightUnit: unit, measurementSystem: .metric).kilograms(displayed: value)
    }

    /// Vrai quand la valeur stockée vaut la valeur par défaut, à l'arrondi près des conversions.
    private static func matches(_ storedKilograms: Double, _ value: Double, unit: WeightUnit) -> Bool {
        abs(storedKilograms - kilograms(value, unit: unit)) < 0.000_5
    }
}
