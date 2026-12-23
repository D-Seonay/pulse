import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

// The target pace (#244): the announcements when the pace leaves the target, and the range under the paces of the run screen.
// Outside the body of `RunText`, which hits SwiftLint's length limit.
extension RunText {
    /// « Ralentis, allure cible 6 minutes 10 à 6 minutes 40 par kilomètre. » on an easy or long run; « Trop rapide,
    /// vise 4 minutes 50 à 5 minutes par kilomètre. » or « Trop lent, … » during an intervals effort.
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

    /// « cible 6:10–6:40 /km » under the paces of the run screen; « efforts 4:45–4:55 /km » for intervals.
    static func paceTargetLine(_ target: RunPaceTarget) -> String {
        let range = PulseUnits.current.paceRange(fastest: target.range.fastest, slowest: target.range.slowest)
        return target.kind == .effort ? String(localized: "efforts \(range)", bundle: .module)
            : String(localized: "cible \(range)", bundle: .module)
    }

    /// « Allure cible, 6 minutes 10 à 6 minutes 40 par kilomètre »; « Allure des efforts, … » for intervals.
    static func paceTargetSpoken(_ target: RunPaceTarget) -> String {
        let range = paceRangeSpoken(target.range)
        return target.kind == .effort ? String(localized: "Allure des efforts, \(range)", bundle: .module)
            : String(localized: "Allure cible, \(range)", bundle: .module)
    }
}
