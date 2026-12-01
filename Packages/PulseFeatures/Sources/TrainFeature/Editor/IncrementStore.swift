import Foundation
import PulseDomain

/// L'incrément de charge d'un exercice, écrit dans `ExerciseSettings` : la fiche exercice et l'éditeur de routine s'en servent.
struct IncrementStore {
    static let range = 0.25...20.0
    static let step = 0.25

    let settings: any ExerciseSettingsRepository

    /// `kg` arrondi au quart de kilo, entre 0,25 et 20 kg. En livres, arrondi au quart de livre entre 0,5 et 44 lb, puis
    /// converti exactement en kilos : 5 lb restent 5 lb.
    static func clamped(_ kg: Double, units: PulseUnits = .current) -> Double {
        guard units.weightUnit == .lb else { return min(max((kg / step).rounded() * step, range.lowerBound), range.upperBound) }
        let bounds = TrainUnits.incrementRange(units: units)
        let pounds = (units.displayedWeight(kilograms: kg) / TrainUnits.incrementStep).rounded() * TrainUnits.incrementStep
        return units.kilograms(displayed: min(max(pounds, bounds.lowerBound), bounds.upperBound))
    }

    /// Enregistre l'incrément (déjà borné) en gardant les autres réglages de l'exercice ; rend le réglage enregistré.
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
