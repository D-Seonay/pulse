import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Les saisies de charge et de distance de l'onglet Séance, dans l'unité affichée (kilos ou livres, kilomètres ou miles). Tout
/// reste stocké en kilos et en kilomètres : ces fonctions pures convertissent à l'entrée et à la sortie des champs.
enum TrainUnits {
    // MARK: Charge

    /// La valeur de départ d'un champ de charge : la charge stockée dans l'unité affichée, arrondie comme elle s'affiche.
    static func displayedWeight(_ kilograms: Double?, units: PulseUnits) -> Double? {
        kilograms.map { units.editableWeight(kilograms: $0) }
    }

    /// La charge à stocker après une saisie dans l'unité affichée. Une saisie égale à la valeur de départ garde la charge
    /// stockée telle quelle : relire « 135 » lb ne réécrit pas 61,23 kg en 61,235 kg (et ne compte pas comme une correction).
    static func storedWeight(displayed value: Double?, previous kilograms: Double?, units: PulseUnits) -> Double? {
        if value == displayedWeight(kilograms, units: units) { return kilograms }
        return value.map { units.kilograms(displayed: $0) }
    }

    /// Un champ de charge lié à une charge stockée en kilos.
    static func weightBinding(_ kilograms: Binding<Double?>, units: PulseUnits) -> Binding<Double?> {
        Binding(get: { displayedWeight(kilograms.wrappedValue, units: units) },
                set: { kilograms.wrappedValue = storedWeight(displayed: $0, previous: kilograms.wrappedValue, units: units) })
    }

    /// Le format d'un champ de charge : deux décimales au plus en kilos, une en livres.
    static func weightFormat(units: PulseUnits) -> FloatingPointFormatStyle<Double> {
        .number.precision(.fractionLength(0...units.weightFractionDigits(2)))
    }

    /// « 100 kg × 5 », « 225 lb × 5 » : l'exemple d'objectif à long terme, une charge ronde dans l'unité affichée.
    static func goalExample(units: PulseUnits) -> String {
        let example = units.weightUnit == .kg ? 100.0 : 225
        return "\(units.displayedWeightText(example, maxFractionDigits: 0)) × 5"
    }

    // MARK: Incrément

    /// Le pas du réglage d'incrément, dans l'unité affichée : un quart de kilo ou un quart de livre.
    static let incrementStep = 0.25

    /// Les bornes de l'incrément dans l'unité affichée : de 0,25 à 20 kg, de 0,5 à 44 lb.
    static func incrementRange(units: PulseUnits) -> ClosedRange<Double> {
        let range = IncrementStore.range
        guard units.weightUnit == .lb else { return range }
        let low = (units.displayedWeight(kilograms: range.lowerBound) / incrementStep).rounded(.up) * incrementStep
        let high = (units.displayedWeight(kilograms: range.upperBound) / incrementStep).rounded(.down) * incrementStep
        return low...high
    }

    /// L'incrément dans l'unité affichée : 2,5 kg font 5 lb.
    static func displayedIncrement(_ kilograms: Double, units: PulseUnits) -> Double {
        units.displayedIncrement(kilograms: kilograms)
    }

    /// « 2,5 kg », « 5 lb ».
    static func incrementText(_ kilograms: Double, units: PulseUnits) -> String {
        units.displayedWeightText(displayedIncrement(kilograms, units: units), maxFractionDigits: 2)
    }

    /// « 2,5 kilos », « 5 livres ».
    static func incrementSpoken(_ kilograms: Double, units: PulseUnits) -> String {
        PulseSpoken.displayedWeight(displayedIncrement(kilograms, units: units), units: units)
    }

    /// L'incrément lié à un incrément stocké en kilos, dans l'unité affichée. Une valeur affichée inchangée garde l'incrément
    /// stocké.
    static func incrementBinding(_ kilograms: Binding<Double>, units: PulseUnits) -> Binding<Double> {
        Binding(get: { displayedIncrement(kilograms.wrappedValue, units: units) }, set: { value in
            guard value != displayedIncrement(kilograms.wrappedValue, units: units) else { return }
            kilograms.wrappedValue = units.kilograms(displayed: value)
        })
    }

    // MARK: Distance

    /// Le pas d'un objectif de distance : un kilomètre ou un mile.
    static let distanceStep = 1.0

    /// Les bornes d'un objectif de distance dans l'unité affichée : de 1 à 60 km, de 1 à 37 mi.
    static func distanceRange(units: PulseUnits) -> ClosedRange<Double> {
        let range = RunDayRules.kilometres
        guard units.distanceUnit == .mi else { return range }
        return range.lowerBound...units.displayedDistance(kilometres: range.upperBound).rounded(.down)
    }

    /// La valeur du réglage de distance : les kilomètres tels quels, des miles entiers (5 km se règlent depuis 3 mi).
    static func displayedDistance(kilometres: Double, units: PulseUnits) -> Double {
        units.distanceUnit == .km ? kilometres : units.displayedDistance(kilometres: kilometres).rounded()
    }

    /// Une distance réglée dans l'unité affichée, en kilomètres pour le stockage.
    static func storedKilometres(displayed value: Double, units: PulseUnits) -> Double {
        units.kilometres(displayed: value)
    }
}
