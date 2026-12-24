import Foundation
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices

/// What the « Pourquoi » screen says about how a measured score is computed: how many nights the HRV baseline rests on (and how many
/// were dropped), where resting heart rate and sleep debt come from, then the morning check-in, kept apart. In the luteal phase, with
/// the cycle taken into account (#243), HRV and resting heart rate say whether they were compared with earlier cycles. Pure.
enum WhyDetails {
    /// One line per signal present, in the order HRV, resting heart rate, sleep; empty for an estimated score or without `insight`.
    static func lines(recovery: DailyRecovery, insight: RecoveryInsight?) -> [String] {
        guard !recovery.isEstimated, let insight else { return [] }
        let present = recovery.presentFactors
        let luteal = insight.cycle.flatMap { $0.phase == .luteal ? $0 : nil }
        var lines: [String] = []
        if present.contains(.hrv) {
            if luteal?.hrvComparedToCycles == true {
                lines.append(lutealHRV)
            } else if let baseline = baseline(insight) {
                lines.append(baseline)
            }
        }
        if present.contains(.restingHeartRate), let source = insight.restingHeartRateSource {
            lines.append(luteal?.restingHeartRateComparedToCycles == true ? lutealRestingHeartRate(source) : restingHeartRate(source))
        }
        if let luteal, !luteal.hrvComparedToCycles, !luteal.restingHeartRateComparedToCycles,
           present.contains(.hrv) || present.contains(.restingHeartRate) {
            lines.append(lutealTooFewCycles)
        }
        if present.contains(.sleep), let debt = insight.sleepDebtMinutes {
            lines.append(sleepDebt(minutes: debt))
        }
        return lines
    }

    // MARK: - Cycle (#243)

    static var lutealHRV: String {
        String(localized: "Phase lutéale : VFC comparée à tes cycles précédents.", bundle: .module)
    }

    static var lutealTooFewCycles: String {
        String(localized: "Phase lutéale : pas encore assez de cycles pour comparer.", bundle: .module)
    }

    static func lutealRestingHeartRate(_ source: RestingHeartRateSource) -> String {
        switch source {
        case .overnightLowest:
            String(localized: "FC au repos : la plus basse de ta nuit, comparée à celle de tes phases lutéales précédentes.",
                   bundle: .module)
        case .appleNearWake:
            String(localized: """
                FC au repos : la valeur d'Apple Santé la plus proche de ton réveil, comparée à celle de tes phases lutéales \
                précédentes.
                """, bundle: .module)
        }
    }

    /// « Ligne de base VFC : médiane de tes 14 nuits d'avant », with the nights dropped for lack of enough measurements.
    static func baseline(_ insight: RecoveryInsight) -> String? {
        let nights = insight.hrvBaselineNights
        guard nights > 0 else { return nil }
        switch insight.hrvSetAsideNights {
        case 0:
            return String(localized: "Ligne de base VFC : médiane de tes \(nights) nuits d'avant.", bundle: .module)
        case 1:
            return String(localized: "Ligne de base VFC : médiane de \(nights) nuits ; 1 nuit écartée, trop peu mesurée.",
                          bundle: .module)
        case let setAside:
            return String(localized: "Ligne de base VFC : médiane de \(nights) nuits ; \(setAside) nuits écartées, trop peu mesurées.",
                          bundle: .module)
        }
    }

    static func restingHeartRate(_ source: RestingHeartRateSource) -> String {
        switch source {
        case .overnightLowest:
            String(localized: "FC au repos : la plus basse de ta nuit, comparée à celle de tes 7 nuits d'avant.", bundle: .module)
        case .appleNearWake:
            String(localized: """
                FC au repos : la valeur d'Apple Santé la plus proche de ton réveil, comparée à celle de tes 7 nuits d'avant.
                """, bundle: .module)
        }
    }

    /// « Dette de sommeil : 3 h 40 sur 7 nuits, qui compte pour 30 % du sommeil. »
    static func sleepDebt(minutes: Int) -> String {
        let share = Int((SleepDebt.shareOfSleepFactor * 100).rounded())
        guard minutes > 0 else {
            return String(localized: "La dette de sommeil (\(share) % du sommeil) est nulle sur 7 nuits.", bundle: .module)
        }
        let debt = PulseFormat.duration(minutes: minutes)
        return String(localized: "Dette de sommeil : \(debt) sur 7 nuits, qui compte pour \(share) % du sommeil.", bundle: .module)
    }

    /// « Ressenti du matin : −2 → 56 »; kept apart from the formula, which stays the one of the measurement. The wording follows the
    /// sign of the displayed points, rounded: −0.4 says « aucun point ». `nil` without a check-in.
    static func feeling(recovery: DailyRecovery, checkIn: CheckIn?) -> String? {
        guard let feeling = recovery.feeling(checkIn) else { return nil }
        let points = WhyContent.rounded(feeling.points)
        let score = WhyContent.rounded(feeling.score)
        let cap = Int(FeelingAdjustment.cap)
        switch points {
        case 0:
            return String(localized: "Ressenti du matin : aucun point, le score reste à \(score) (± \(cap) au plus).", bundle: .module)
        case let positive where positive > 0:
            return String(localized: "Ressenti du matin : +\(positive) → \(score) (± \(cap) au plus).", bundle: .module)
        case let negative:
            return String(localized: "Ressenti du matin : −\(-negative) → \(score) (± \(cap) au plus).", bundle: .module)
        }
    }
}
