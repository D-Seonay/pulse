import Foundation
import PulseDesignSystem
import PulseDomain

/// The texts of the recovery card and what it shows. Pure functions.
enum RecoveryCardText {
    /// « Récupération 58 sur 100, fatigue modérée », followed by the spoken marker (« estimé », « en calibration, 9 nuits ») if any.
    static func gaugeLabel(recovery: DailyRecovery, marker: String?) -> String {
        let base = RecoveryGauge.accessibilityLabel(score: recovery.score, category: recovery.category)
        guard let marker, !marker.isEmpty else { return base }
        return String(localized: "\(base), \(marker)", bundle: .module)
    }

    /// Under the gauge of an estimated score, where it comes from: the sentence of « Pourquoi ce score ? ». `nil` for a measured score.
    static func estimatedNote(for recovery: DailyRecovery) -> String? {
        guard recovery.isEstimated else { return nil }
        return String(localized: "Pas de données de nuit : ce score vient de ton check-in.", bundle: .module)
    }

    /// The Sleep, Variability and resting heart rate columns appear only if at least one factor has a value:
    /// three dashes tell nothing.
    static func showsFactors(_ factors: [FactorDisplay]) -> Bool {
        factors.contains { !$0.isMissing }
    }
}
