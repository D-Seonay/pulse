import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

// L'allure cible (#244) : les annonces quand l'allure sort de la cible, et la fourchette sous les allures de l'écran de course.
// Hors du corps de `RunText`, qui touche la limite de longueur de SwiftLint.
extension RunText {
    /// « Ralentis, allure cible 6 minutes 10 à 6 minutes 40 par kilomètre. » sur une sortie facile ou longue ; « Trop rapide,
    /// vise 4 minutes 50 à 5 minutes par kilomètre. » ou « Trop lent, … » pendant un effort de fractionné.
    static func paceAlertSpoken(_ alert: RunPaceAlert) -> String {
        switch alert {
        case .slowDown(let range):
            String(localized: "Ralentis, allure cible \(paceRangeSpoken(range)).", bundle: .module)
        case .tooFast(let range):
            String(localized: "Trop rapide, vise \(paceRangeSpoken(range)).", bundle: .module)
        case .tooSlow(let range):
            String(localized: "Trop lent, vise \(paceRangeSpoken(range)).", bundle: .module)
        }
    }

    /// « 6 minutes 10 à 6 minutes 40 par kilomètre ».
    static func paceRangeSpoken(_ range: RunPaceRange) -> String {
        PulseSpoken.paceRange(fastest: range.fastest, slowest: range.slowest)
    }

    /// « cible 6:10–6:40 /km » sous les allures de l'écran de course ; « efforts 4:45–4:55 /km » pour un fractionné.
    static func paceTargetLine(_ target: RunPaceTarget) -> String {
        let range = PulseUnits.current.paceRange(fastest: target.range.fastest, slowest: target.range.slowest)
        return target.kind == .effort ? String(localized: "efforts \(range)", bundle: .module)
            : String(localized: "cible \(range)", bundle: .module)
    }

    /// « Allure cible, 6 minutes 10 à 6 minutes 40 par kilomètre » ; « Allure des efforts, … » pour un fractionné.
    static func paceTargetSpoken(_ target: RunPaceTarget) -> String {
        let range = paceRangeSpoken(target.range)
        return target.kind == .effort ? String(localized: "Allure des efforts, \(range)", bundle: .module)
            : String(localized: "Allure cible, \(range)", bundle: .module)
    }
}
