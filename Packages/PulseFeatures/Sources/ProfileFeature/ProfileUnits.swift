import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// Les saisies de poids du profil (pesée, incréments, barres, disques) dans l'unité affichée : kilos ou livres. Tout reste stocké
/// en kilos ; ces fonctions pures convertissent à l'aller et au retour, et donnent les bornes et les pas de chaque unité.
enum ProfileUnits {
    // MARK: Pesée

    /// Le poids tapé, dans l'unité affichée : « 78,4 » ou « 78.4 », espaces autour ignorés ; `nil` vide ou illisible.
    static func typedValue(_ text: String) -> Double? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              let value = Double(text), value.isFinite else { return nil }
        return value
    }

    /// Le texte de départ d'un poids stocké : « 78,4 » en kilos, « 172,8 » en livres (une décimale).
    static func weightText(kilograms: Double, units: PulseUnits) -> String {
        units.displayedWeightNumber(units.editableWeight(kilograms: kilograms), maxFractionDigits: 2)
    }

    /// L'exemple grisé du champ de pesée, 78,4 kg dans l'unité affichée : « 78,4 » en kilos, « 172,8 » en livres, avec le
    /// séparateur décimal de la langue (« 78.4 » en anglais).
    static func weighInPrompt(units: PulseUnits) -> String {
        units.displayedWeightNumber(units.displayedWeight(kilograms: 78.4), maxFractionDigits: 1)
    }

    /// Les bornes d'une pesée dans l'unité affichée : 20 et 400 en kilos ; arrondies vers l'intérieur en livres (45 et 881), pour
    /// qu'une valeur annoncée valide le soit vraiment.
    static func weighInBounds(units: PulseUnits) -> (low: Double, high: Double) {
        let range = BodyService.weightRange
        guard units.weightUnit == .lb else { return (range.lowerBound, range.upperBound) }
        return (units.displayedWeight(kilograms: range.lowerBound).rounded(.up),
                units.displayedWeight(kilograms: range.upperBound).rounded(.down))
    }

    /// « Entre un poids entre 20 et 400 kilos. », « … entre 45 et 881 livres. »
    static func invalidWeightMessage(units: PulseUnits) -> String {
        let bounds = weighInBounds(units: units)
        let low = units.displayedWeightNumber(bounds.low, maxFractionDigits: 0)
        let high = units.displayedWeightNumber(bounds.high, maxFractionDigits: 0)
        let name = PulseSpoken.weightUnitName(units: units)
        return String(localized: "Entre un poids entre \(low) et \(high) \(name).", bundle: .module)
    }

    /// « Poids en kilos », « Poids en livres » : le titre de la feuille de pesée.
    static func weighInHeader(units: PulseUnits) -> String {
        String(localized: "Poids en \(PulseSpoken.weightUnitName(units: units))", bundle: .module)
    }

    /// « Poids, en kilos », « Poids, en livres » : le champ de la pesée et l'axe du graphique.
    static func weightFieldLabel(units: PulseUnits) -> String {
        String(localized: "Poids, en \(PulseSpoken.weightUnitName(units: units))", bundle: .module)
    }

    // MARK: Réglages

    /// Les incréments de charge : de 0,5 à 10 kg par 0,5 kg, de 1 à 25 lb par 0,5 lb.
    static func incrementRange(units: PulseUnits) -> ClosedRange<Double> {
        units.weightUnit == .kg ? 0.5...10 : 1...25
    }

    static func incrementStep(units: PulseUnits) -> Double { 0.5 }

    /// Le poids d'une barre : de 2 à 40 kg par 0,5 kg, de 5 à 90 lb par livre.
    static func barRange(units: PulseUnits) -> ClosedRange<Double> {
        units.weightUnit == .kg ? 2...40 : 5...90
    }

    static func barStep(units: PulseUnits) -> Double {
        units.weightUnit == .kg ? 0.5 : 1
    }

    /// Les disques proposés, dans l'unité affichée, du plus lourd au plus léger.
    static func plateChoices(units: PulseUnits) -> [Double] {
        units.weightUnit == .kg ? [25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5] : [55, 45, 35, 25, 15, 10, 5, 2.5, 1.25]
    }

    /// Les disques proposés, en kilos stockés : un disque disponible proche (à l'arrondi des conversions) garde sa valeur
    /// stockée, pour que la puce le reconnaisse et le retire exactement.
    /// Un disque disponible qui n'est pas dans la liste (réglé dans l'autre unité, 25 kg ≈ 55,1 lb) s'y ajoute, à sa place, pour
    /// rester visible et pouvoir être retiré.
    static func plateOptions(units: PulseUnits, available: [Double]) -> [(kilograms: Double, label: String)] {
        let listed = plateChoices(units: units).map { value in
            let converted = units.kilograms(displayed: value)
            return available.first { abs($0 - converted) < 0.000_5 } ?? converted
        }
        let extra = available.filter { stored in !listed.contains { abs($0 - stored) < 0.000_5 } }
        return (listed + extra).sorted(by: >).map { kilograms in
            // Deux décimales même en livres : le disque de 1,25 lb ne s'arrondit pas.
            (kilograms, PulseFormat.decimal(units.editableWeight(kilograms: kilograms), maxFractionDigits: 2))
        }
    }

    /// Une valeur stockée en kilos, telle qu'un pas de réglage la montre (une décimale en livres).
    static func displayed(_ kilograms: Double, units: PulseUnits) -> Double {
        units.editableWeight(kilograms: kilograms)
    }

    /// « Disques disponibles (kg) », « Disques disponibles (lb) ».
    static func platesTitle(units: PulseUnits) -> String {
        String(localized: "Disques disponibles (\(units.weightSymbol))", bundle: .module)
    }

    /// « Garde au moins un disque et une barre de plus de 0 kilo. », « … de plus de 0 livre. »
    static func invalidPlatesMessage(units: PulseUnits) -> String {
        String(localized: "Garde au moins un disque et une barre de plus de \(PulseSpoken.displayedWeight(0, units: units)).",
               bundle: .module)
    }

    /// « Une phrase dite à chaque kilomètre : la distance, le temps et l'allure. » Les annonces restent au kilomètre, même en
    /// miles : les temps par kilomètre sont stockés avec la course.
    static var runAnnouncementsFooter: String {
        String(localized: "Une phrase dite à chaque kilomètre : la distance, le temps et l'allure.", bundle: .module)
    }
}
