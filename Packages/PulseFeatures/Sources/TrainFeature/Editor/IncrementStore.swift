import Foundation
import PulseDomain

/// The load increment of an exercise, written in `ExerciseSettings`: the exercise detail screen and the routine editor use it.
struct IncrementStore {
    static let range = 0.25...20.0
    static let step = 0.25

    let settings: any ExerciseSettingsRepository

    /// `kg` rounded to the quarter kilo, between 0.25 and 20 kg. In pounds, rounded to the quarter pound between 0.5 and 44 lb, then
    /// converted exactly to kilos: 5 lb stay 5 lb.
    static func clamped(_ kg: Double, units: PulseUnits = .current) -> Double {
        guard units.weightUnit == .lb else { return min(max((kg / step).rounded() * step, range.lowerBound), range.upperBound) }
        let bounds = TrainUnits.incrementRange(units: units)
        let pounds = (units.displayedWeight(kilograms: kg) / TrainUnits.incrementStep).rounded() * TrainUnits.incrementStep
        return units.kilograms(displayed: min(max(pounds, bounds.lowerBound), bounds.upperBound))
    }

    /// Saves the increment (already bounded) keeping the other settings of the exercise; returns the saved setting.
    @discardableResult
    func save(_ kg: Double, for reference: ExerciseReference, now: Date) async throws -> ExerciseSettings {
        var current = try await settings.settings(for: reference)
            ?? ExerciseSettings(exercise: reference, createdAt: now, updatedAt: now)
        current.incrementKg = Self.clamped(kg)
        current.updatedAt = now
        try await settings.save(current)
        return current
    }
}
