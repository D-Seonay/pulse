import Foundation
import PulseDomain

extension SessionDetailModel {
    /// « kg × rép. » as soon as a set is loaded and counted in reps; « kg × durée » when the loaded sets are
    /// all held; `nil` without any load (« 8 », « 45 s » read on their own).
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
