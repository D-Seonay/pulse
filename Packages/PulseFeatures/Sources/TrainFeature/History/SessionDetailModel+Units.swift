import Foundation
import PulseDomain

extension SessionDetailModel {
    /// « kg × rép. » dès qu'une série est chargée et comptée en répétitions ; « kg × durée » quand les séries chargées sont
    /// toutes tenues ; `nil` sans aucune charge (« 8 », « 45 s » se lisent seuls).
    static func unitText(of sets: [WorkoutSet], units: PulseUnits = .current) -> String? {
        let loaded = sets.filter { ($0.actualWeightKg ?? 0) > 0 }
        guard !loaded.isEmpty else { return nil }
        let symbol = units.weightSymbol
        if loaded.contains(where: { ($0.actualReps ?? 0) > 0 }) {
            return String(localized: "\(symbol) × rép.", bundle: .module)
        }
        guard loaded.contains(where: { ($0.durationSeconds ?? 0) > 0 }) else { return nil }
        return String(localized: "\(symbol) × durée", bundle: .module)
    }
}
