import Foundation
import PulseDomain
import PulseServices
import SwiftUI
import Testing
@testable import TrainFeature

/// Load and distance inputs of the Train tab in the displayed unit: stored in kilograms and kilometers.
@Suite struct TrainUnitsTests {
    private let kilos = PulseUnits(weightUnit: .kg, measurementSystem: .metric)
    private let pounds = PulseUnits(weightUnit: .lb, measurementSystem: .metric)
    private let miles = PulseUnits(weightUnit: .kg, measurementSystem: .us)

    @Test func weightFieldsStartAndCommitInPounds() {
        let stored = pounds.kilograms(displayed: 135)
        #expect(TrainUnits.displayedWeight(61.23, units: pounds) == 135)
        #expect(TrainUnits.displayedWeight(nil, units: pounds) == nil)
        // Reading the displayed value back keeps the stored load; any other value is converted to kilograms.
        #expect(TrainUnits.storedWeight(displayed: 135, previous: 61.23, units: pounds) == 61.23)
        #expect(TrainUnits.storedWeight(displayed: 135, previous: nil, units: pounds) == stored)
        #expect(TrainUnits.storedWeight(displayed: nil, previous: 61.23, units: pounds) == nil)
        #expect(TrainUnits.storedWeight(displayed: 62.5, previous: 60, units: kilos) == 62.5)
    }

    @Test func incrementsAreSetInPounds() {
        #expect(TrainUnits.incrementText(pounds.kilograms(displayed: 5), units: pounds) == "5 lb")
        #expect(TrainUnits.incrementText(2.5, units: pounds) == "5,5 lb")
        #expect(TrainUnits.incrementText(2.5, units: kilos) == "2,5 kg")
        #expect(TrainUnits.incrementSpoken(pounds.kilograms(displayed: 5), units: pounds) == "5 livres")
        // The stepper moves one step in both directions: 5 lb → 5.25 lb → 5 lb, without getting stuck or rewriting the value.
        var stored = pounds.kilograms(displayed: 5)
        let binding = Binding(get: { stored }, set: { stored = $0 })
        let shown = TrainUnits.incrementBinding(binding, units: pounds)
        shown.wrappedValue += TrainUnits.incrementStep
        #expect(shown.wrappedValue == 5.25)
        shown.wrappedValue -= TrainUnits.incrementStep
        #expect(shown.wrappedValue == 5)
        #expect(TrainUnits.incrementRange(units: kilos) == 0.25...20)
        #expect(TrainUnits.incrementRange(units: pounds) == 0.75...44)
        // An increment in pounds is saved exactly: 5 lb stay 5 lb, not 2.25 kg.
        let five = IncrementStore.clamped(pounds.kilograms(displayed: 5), units: pounds)
        #expect(abs(pounds.displayedWeight(kilograms: five) - 5) < 0.000_001)
        #expect(IncrementStore.clamped(2.3, units: kilos) == 2.25)
    }

    @Test func distanceGoalsAreSetInMiles() {
        #expect(TrainUnits.displayedDistance(kilometres: 5, units: miles) == 3)
        #expect(TrainUnits.displayedDistance(kilometres: 5, units: kilos) == 5)
        #expect(abs(TrainUnits.storedKilometres(displayed: 3, units: miles) - 4.828_032) < 0.000_001)
        #expect(TrainUnits.distanceRange(units: miles) == 1...37)
        #expect(TrainUnits.distanceRange(units: kilos) == RunDayRules.kilometres)
    }

    @MainActor @Test func migratedTextsFollowTheUnit() {
        #expect(TrainUnits.goalExample(units: kilos) == "100 kg × 5")
        #expect(TrainUnits.goalExample(units: pounds) == "225 lb × 5")
        #expect(TrainText.correctionFieldLabel(.weight, setNumber: 2, units: pounds) == "Charge de la série 2, en livres")
        let set = WorkoutSet(order: 0, exercise: .content(id: "bench-press-barbell"), exerciseName: "Exercice", setType: .working,
                             actualWeightKg: pounds.kilograms(displayed: 135), actualReps: 5)
        #expect(SessionDetailModel.text(of: set, units: pounds) == "135 × 5")
        #expect(SessionDetailModel.text(of: set, units: kilos) == "61,23 × 5")
        #expect(ExerciseHistory.weightText(61.23, isAssisted: true, units: pounds) == "\u{2212}135")
    }

    /// #165: the sets unit, once per exercise, only if it has a loaded set.
    @MainActor @Test func sessionBlockUnitSaysWhatTheNumbersAre() {
        func set(kg: Double?, reps: Int? = nil, seconds: Int? = nil) -> WorkoutSet {
            WorkoutSet(order: 0, exercise: .content(id: "bench-press-barbell"), exerciseName: "Exercice", setType: .working,
                       actualWeightKg: kg, actualReps: reps, durationSeconds: seconds)
        }
        #expect(SessionDetailModel.unitText(of: [set(kg: 70, reps: 5)], units: kilos) == "kg × rép.")
        #expect(SessionDetailModel.unitText(of: [set(kg: nil, reps: 8), set(kg: 20, reps: 14)], units: pounds) == "lb × rép.")
        #expect(SessionDetailModel.unitText(of: [set(kg: 10, seconds: 45)], units: kilos) == "kg × durée")
        #expect(SessionDetailModel.unitText(of: [set(kg: nil, reps: 8), set(kg: 0, seconds: 45)], units: kilos) == nil)
    }
}
