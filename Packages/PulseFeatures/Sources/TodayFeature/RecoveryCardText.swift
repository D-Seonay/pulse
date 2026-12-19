import Foundation
import PulseDesignSystem
import PulseDomain

/// Les textes de la carte de récupération et ce qu'elle montre. Des fonctions pures.
enum RecoveryCardText {
    /// « Récupération 58 sur 100, fatigue modérée », suivi du marqueur parlé (« estimé », « en calibration, 9 nuits ») s'il y en a.
    static func gaugeLabel(recovery: DailyRecovery, marker: String?) -> String {
        let base = RecoveryGauge.accessibilityLabel(score: recovery.score, category: recovery.category)
        guard let marker, !marker.isEmpty else { return base }
        return String(localized: "\(base), \(marker)", bundle: .module)
    }

    /// Sous la jauge d'un score estimé, d'où il vient : la phrase de « Pourquoi ce score ? ». `nil` pour un score mesuré.
    static func estimatedNote(for recovery: DailyRecovery) -> String? {
        guard recovery.isEstimated else { return nil }
        return String(localized: "Pas de données de nuit : ce score vient de ton check-in.", bundle: .module)
    }

    /// Les colonnes Sommeil, Variabilité et FC repos n'apparaissent que si au moins un facteur a une valeur :
    /// trois tirets n'apprennent rien.
    static func showsFactors(_ factors: [FactorDisplay]) -> Bool {
        factors.contains { !$0.isMissing }
    }
}
