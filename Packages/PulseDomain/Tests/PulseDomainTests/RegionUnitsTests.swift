import Foundation
@testable import PulseDomain
import Testing

/// Les unités d'un nouveau profil d'après la région (issue #195) : livres, pieds et pouces aux États-Unis ; kilos, pieds et
/// pouces au Royaume-Uni ; kilos et centimètres ailleurs.
@Suite("Unités par défaut de la région")
struct RegionUnitsTests {
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)

    private func lb(_ kilograms: Double) -> Double {
        (pounds.displayedWeight(kilograms: kilograms) * 1_000).rounded() / 1_000
    }

    @Test("l'unité de poids : livres aux États-Unis, kilos au Royaume-Uni et en région métrique")
    func weightUnitFollowsTheRegion() {
        #expect(WeightUnit.regionDefault(for: .us) == .lb)
        #expect(WeightUnit.regionDefault(for: .uk) == .kg)
        #expect(WeightUnit.regionDefault(for: .metric) == .kg)
    }

    @Test("la taille : pieds et pouces aux États-Unis et au Royaume-Uni, centimètres ailleurs")
    func heightUnitFollowsTheRegion() {
        #expect(PulseUnits(measurementSystem: .us).heightUnit == .feetAndInches)
        #expect(PulseUnits(measurementSystem: .uk).heightUnit == .feetAndInches)
        #expect(PulseUnits(measurementSystem: .metric).heightUnit == .centimeters)
    }

    @Test("un nouveau profil américain : livres, barre de 45 lb, disques et incréments en livres")
    func aNewProfileInTheUSIsInPounds() {
        var profile = UserProfile()
        WeightUnitDefaults.applyRegionDefaults(to: &profile, measurementSystem: .us)
        #expect(profile.weightUnit == .lb)
        #expect(lb(profile.barWeightKg) == 45)
        #expect(profile.availablePlatesKg.map(lb) == [45, 35, 25, 10, 5, 2.5])
        #expect(lb(profile.upperIncrementKg) == 5 && lb(profile.lowerIncrementKg) == 10)
    }

    @Test("un nouveau profil britannique ou métrique reste en kilos, matériel inchangé")
    func aNewProfileElsewhereStaysInKilograms() {
        for system in [Locale.MeasurementSystem.uk, .metric] {
            var profile = UserProfile()
            WeightUnitDefaults.applyRegionDefaults(to: &profile, measurementSystem: system)
            #expect(profile == UserProfile(id: profile.id, createdAt: profile.createdAt, updatedAt: profile.updatedAt))
        }
    }

    @Test("les incréments d'un niveau, dans l'unité du profil")
    func levelIncrementsFollowTheUnit() {
        let kilos = WeightUnitDefaults.incrementsKg(advanced: false, in: .kg)
        #expect(kilos.upper == 2.5 && kilos.lower == 5)
        let fineKilos = WeightUnitDefaults.incrementsKg(advanced: true, in: .kg)
        #expect(fineKilos.upper == 1.25 && fineKilos.lower == 2.5)
        let inPounds = WeightUnitDefaults.incrementsKg(advanced: false, in: .lb)
        #expect(lb(inPounds.upper) == 5 && lb(inPounds.lower) == 10)
        let fineInPounds = WeightUnitDefaults.incrementsKg(advanced: true, in: .lb)
        #expect(lb(fineInPounds.upper) == 2.5 && lb(fineInPounds.lower) == 5)
    }

    // MARK: - Pieds et pouces

    @Test("des centimètres en pieds et pouces, au pouce le plus proche")
    func centimetersToFeetAndInches() {
        #expect(ImperialHeight(centimeters: 180) == ImperialHeight(feet: 5, inches: 11))
        #expect(ImperialHeight(centimeters: 178) == ImperialHeight(feet: 5, inches: 10))
        #expect(ImperialHeight(centimeters: 152.4) == ImperialHeight(feet: 5, inches: 0))
        // 182,4 cm font 71,8 pouces : 6 pieds 0, jamais « 5 pieds 12 ».
        #expect(ImperialHeight(centimeters: 182.4) == ImperialHeight(feet: 6, inches: 0))
        #expect(ImperialHeight(centimeters: .nan) == ImperialHeight(feet: 0, inches: 0))
        #expect(ImperialHeight(centimeters: -20) == ImperialHeight(feet: 0, inches: 0))
    }

    @Test("des pieds et pouces en centimètres ; des pouces au-delà de 11 reportés sur les pieds")
    func feetAndInchesToCentimeters() {
        #expect(abs(ImperialHeight(feet: 5, inches: 11).centimeters - 180.34) < 0.000_1)
        #expect(ImperialHeight(feet: 6, inches: 0).centimeters == 182.88)
        #expect(ImperialHeight(feet: 0, inches: 71) == ImperialHeight(feet: 5, inches: 11))
        #expect(ImperialHeight(feet: -2, inches: 3) == ImperialHeight(feet: 0, inches: 0))
    }

    @Test("une taille non modifiée garde sa valeur en centimètres ; modifiée, elle tombe sur un pouce entier")
    func editingKeepsOrSnaps() {
        // Même pieds et pouces qu'avant : la valeur stockée (celle d'Apple Santé, par exemple) reste.
        #expect(ImperialHeight.centimeters(feet: 5, inches: 10, replacing: 178) == 178)
        #expect(ImperialHeight.centimeters(feet: 5, inches: 11, replacing: 178).map { abs($0 - 180.34) < 0.000_1 } == true)
        #expect(ImperialHeight.centimeters(feet: 5, inches: nil, replacing: nil) == 152.4)
        #expect(ImperialHeight.centimeters(feet: nil, inches: 4, replacing: 178) == nil)
    }

    /// Le choix reste dans la plage acceptée (100 à 250 cm, soit 3 pi 4 po à 8 pi 2 po) : choisir « 3 pi » sans taille donne
    /// 3 pi 4 po, pas 3 pi 0 po que les Paramètres refuseraient en laissant les pouces inaccessibles.
    @Test("au changement de pieds, les pouces reviennent dans la plage acceptée")
    func theChoiceIsClampedToTheAcceptedRange() {
        let low = ImperialHeight(feet: 3, inches: 4).centimeters
        let high = ImperialHeight(feet: 8, inches: 2).centimeters
        #expect(ImperialHeight.centimeters(feet: 3, inches: nil, replacing: nil) == low)
        #expect(ImperialHeight.centimeters(feet: 3, inches: 2, replacing: ImperialHeight(feet: 4, inches: 2).centimeters) == low)
        #expect(ImperialHeight.centimeters(feet: 3, inches: 11, replacing: low) == ImperialHeight(feet: 3, inches: 11).centimeters)
        #expect(ImperialHeight.centimeters(feet: 8, inches: 5, replacing: ImperialHeight(feet: 7, inches: 5).centimeters) == high)
        #expect(ImperialHeight.centimeters(feet: 8, inches: 1, replacing: high) == ImperialHeight(feet: 8, inches: 1).centimeters)
        #expect(ImperialHeight.centimeters(feet: 2, inches: 0, replacing: nil) == low)
        #expect(ImperialHeight.centimeters(feet: 9, inches: 0, replacing: nil) == high)
        for feet in 3...8 {
            for inches in 0..<12 {
                let centimeters = ImperialHeight.centimeters(feet: feet, inches: inches, replacing: nil) ?? 0
                #expect(HeightLimits.centimeters.contains(centimeters), "\(feet) pi \(inches) po")
            }
        }
    }
}
