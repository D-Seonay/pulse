import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// Les textes de l'objectif de poids : la ligne de la carte et de l'écran Poids, l'étiquette de la courbe, et leurs versions
/// lues par VoiceOver.
extension ProfileText {
    /// « Objectif 75 kg · encore 3,2 kg à perdre », « … à prendre », ou « Objectif 75 kg atteint ».
    static func goalLine(_ goal: WeightGoal) -> String {
        let target = weight(goal.targetKg)
        if goal.isReached { return String(localized: "Objectif \(target) atteint", bundle: .module) }
        let remaining = weight(goal.remainingKg)
        switch goal.direction {
        case .lose: return String(localized: "Objectif \(target) · encore \(remaining) à perdre", bundle: .module)
        case .gain: return String(localized: "Objectif \(target) · encore \(remaining) à prendre", bundle: .module)
        }
    }

    /// « objectif 75 kilos, encore 3,2 kilos à perdre », « … à prendre », ou « objectif 75 kilos atteint ».
    static func goalSpoken(_ goal: WeightGoal) -> String {
        let target = weightSpoken(goal.targetKg)
        if goal.isReached { return String(localized: "objectif \(target) atteint", bundle: .module) }
        let remaining = weightSpoken(goal.remainingKg)
        switch goal.direction {
        case .lose: return String(localized: "objectif \(target), encore \(remaining) à perdre", bundle: .module)
        case .gain: return String(localized: "objectif \(target), encore \(remaining) à prendre", bundle: .module)
        }
    }

    /// « Objectif 75 kg » : sans tendance, l'objectif seul.
    static func goalTarget(_ kilograms: Double) -> String {
        String(localized: "Objectif \(weight(kilograms))", bundle: .module)
    }

    /// « objectif 75 kilos ».
    static func goalTargetSpoken(_ kilograms: Double) -> String {
        String(localized: "objectif \(weightSpoken(kilograms))", bundle: .module)
    }

    /// La ligne sous la tendance : l'écart quand il y a une tendance, l'objectif seul sinon ; `nil` sans objectif.
    static func goalLine(target: Double?, current: Double?) -> String? {
        guard let target else { return nil }
        return WeightGoal(targetKg: target, currentKg: current).map(goalLine) ?? goalTarget(target)
    }

    /// La même ligne, lue par VoiceOver.
    static func goalLineSpoken(target: Double?, current: Double?) -> String? {
        guard let target else { return nil }
        return WeightGoal(targetKg: target, currentKg: current).map(goalSpoken) ?? goalTargetSpoken(target)
    }

    /// « Poids visé, en kilos », « Poids visé, en livres ».
    static func goalFieldLabel(units: PulseUnits) -> String {
        String(localized: "Poids visé, en \(PulseSpoken.weightUnitName(units: units))", bundle: .module)
    }

    /// Le poids visé dans le champ de l'écran Poids, dans l'unité de l'app : « 75 », « 165,5 » ; vide sans objectif.
    static func goalFieldText(_ kilograms: Double?, units: PulseUnits = .current) -> String {
        kilograms.map { ProfileUnits.weightText(kilograms: $0, units: units) } ?? ""
    }
}
