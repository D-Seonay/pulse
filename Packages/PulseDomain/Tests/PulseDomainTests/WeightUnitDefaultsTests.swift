import Foundation
@testable import PulseDomain
import Testing

@Suite("Matériel par défaut au changement d'unité")
struct WeightUnitDefaultsTests {
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)

    private func lb(_ kilograms: Double) -> Double {
        (pounds.displayedWeight(kilograms: kilograms) * 1_000).rounded() / 1_000
    }

    @Test("en livres, les valeurs par défaut des kilos deviennent celles des livres")
    func defaultsSwapToPounds() {
        var profile = UserProfile()
        WeightUnitDefaults.switchUnit(of: &profile, to: .lb)
        #expect(profile.weightUnit == .lb)
        #expect(lb(profile.barWeightKg) == 45)
        #expect(lb(profile.womenBarWeightKg) == 35)
        #expect(lb(profile.ezBarWeightKg) == 25)
        #expect(lb(profile.trapBarWeightKg) == 55)
        #expect(profile.availablePlatesKg.map(lb) == [45, 35, 25, 10, 5, 2.5])
        #expect(lb(profile.upperIncrementKg) == 5)
        #expect(lb(profile.lowerIncrementKg) == 10)
    }

    @Test("retour en kilos : les valeurs par défaut des livres redeviennent celles des kilos")
    func defaultsSwapBackToKilograms() {
        var profile = UserProfile(upperIncrementKg: 1.25, lowerIncrementKg: 2.5)
        WeightUnitDefaults.switchUnit(of: &profile, to: .lb)
        #expect(lb(profile.upperIncrementKg) == 2.5 && lb(profile.lowerIncrementKg) == 5)
        WeightUnitDefaults.switchUnit(of: &profile, to: .kg)
        #expect(profile.weightUnit == .kg)
        #expect(profile.barWeightKg == 20 && profile.womenBarWeightKg == 15)
        #expect(profile.ezBarWeightKg == 10 && profile.trapBarWeightKg == 25)
        #expect(profile.availablePlatesKg == [25, 20, 15, 10, 5, 2.5, 1.25])
        #expect(profile.upperIncrementKg == 1.25 && profile.lowerIncrementKg == 2.5)
    }

    @Test("une valeur réglée à la main reste telle quelle, les autres groupes changent")
    func customisedValuesAreKept() {
        var profile = UserProfile(upperIncrementKg: 2, lowerIncrementKg: 5, barWeightKg: 18,
                                  availablePlatesKg: [20, 10, 5])
        WeightUnitDefaults.switchUnit(of: &profile, to: .lb)
        #expect(profile.barWeightKg == 18)
        #expect(profile.availablePlatesKg == [20, 10, 5])
        #expect(profile.upperIncrementKg == 2 && profile.lowerIncrementKg == 5)
        #expect(lb(profile.womenBarWeightKg) == 35)
        var back = profile
        back.availablePlatesKg = [10, 5]
        WeightUnitDefaults.switchUnit(of: &back, to: .kg)
        #expect(back.availablePlatesKg == [10, 5] && back.barWeightKg == 18 && back.womenBarWeightKg == 15)
    }

    @Test("la même unité ne change rien")
    func sameUnitIsANoOp() {
        var profile = UserProfile(barWeightKg: 18)
        let before = profile
        WeightUnitDefaults.switchUnit(of: &profile, to: .kg)
        #expect(profile == before)
    }

    @Test("un profil déjà en livres avec le matériel en kilos prend une fois celui en livres")
    func legacyPoundProfileAdoptsPoundDefaultsOnce() {
        var profile = UserProfile(weightUnit: .lb)
        #expect(WeightUnitDefaults.adoptPoundDefaultsIfNeeded(&profile))
        #expect(lb(profile.barWeightKg) == 45)
        #expect(profile.availablePlatesKg.map(lb) == [45, 35, 25, 10, 5, 2.5])
        #expect(lb(profile.upperIncrementKg) == 5 && lb(profile.lowerIncrementKg) == 10)
        #expect(!WeightUnitDefaults.adoptPoundDefaultsIfNeeded(&profile))
        var kilos = UserProfile()
        let before = kilos
        #expect(!WeightUnitDefaults.adoptPoundDefaultsIfNeeded(&kilos))
        #expect(kilos == before)
    }
}
