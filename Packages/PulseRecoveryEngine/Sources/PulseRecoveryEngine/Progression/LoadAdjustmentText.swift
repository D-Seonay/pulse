import Foundation
import PulseDomain

/// L'ajustement nommé d'un exercice : « <Nom> : +2,5 kg sur 2 séries, 12 répétitions atteintes la dernière fois ». Une seule
/// raison par exercice, dans cet ordre : la hausse (avec l'effort facile qui l'a doublée), l'assistance à 0, la charge gardée
/// pour confirmer un maximum fait à un RPE dur, puis les deux répétitions de plus d'un effort facile.
enum LoadAdjustmentText {
    static func adjustment(name: String, outcomes: [LoadProgression.Outcome], context: LoadProgression.Context) -> SessionAdjustment? {
        let increases = outcomes.compactMap { outcome -> (deltaKg: Double, reached: Int)? in
            if case .increased(let deltaKg, let reached) = outcome { return (deltaKg, reached) }
            return nil
        }
        if let first = increases.first {
            let isAssisted = context.loadKind == .assisted
            let delta = increases.map(\.deltaKg).max() ?? first.deltaKg
            var reason = reason(name: name, deltaKg: delta, sets: increases.count, reached: first.reached, context: context)
            if let easy = context.easyRPE {
                reason += String(localized: ", effort facile (RPE \(decimal(easy)))", bundle: .module)
            }
            return SessionAdjustment(kind: .load, reason: reason, value: isAssisted ? -delta : delta)
        }
        if let atZero = outcomes.compactMap({ outcome -> Int? in
            if case .assistanceAtZero(let reached) = outcome { return reached }
            return nil
        }).first {
            let reached = reachedText(atZero, context: context)
            let reason = String(localized: "\(name) : assistance à 0, \(reached) ; passe au poids du corps pour lester", bundle: .module)
            return SessionAdjustment(kind: .load, reason: reason, value: 0)
        }
        if let confirming = outcomes.compactMap({ outcome -> (reached: Int, rpe: Double)? in
            if case .confirming(let reached, let rpe) = outcome { return (reached, rpe) }
            return nil
        }).first {
            let reached = context.tracksDuration
                ? String(localized: "\(confirming.reached) secondes", bundle: .module)
                : String(localized: "\(confirming.reached) répétitions", bundle: .module)
            let rpe = decimal(confirming.rpe)
            let reason = String(localized: "\(name) : \(reached) à RPE \(rpe) la dernière fois, même charge pour confirmer",
                                bundle: .module)
            return SessionAdjustment(kind: .load, reason: reason, value: 0)
        }
        guard let easy = context.easyRPE, outcomes.contains(.easyReps) else { return nil }
        let reason = String(localized: "\(name) : +2 répétitions par série, effort facile (RPE \(decimal(easy)))", bundle: .module)
        return SessionAdjustment(kind: .load, reason: reason, value: 0)
    }

    private static func reason(name: String, deltaKg: Double, sets: Int, reached: Int, context: LoadProgression.Context) -> String {
        let delta = kilograms(deltaKg)
        let change = context.loadKind == .assisted
            ? String(localized: "assistance −\(delta) kg", bundle: .module)
            : String(localized: "+\(delta) kg", bundle: .module)
        let setsText = sets == 1
            ? String(localized: "sur 1 série", bundle: .module)
            : String(localized: "sur \(sets) séries", bundle: .module)
        return String(localized: "\(name) : \(change) \(setsText), \(reachedText(reached, context: context))", bundle: .module)
    }

    private static func reachedText(_ reached: Int, context: LoadProgression.Context) -> String {
        context.tracksDuration
            ? String(localized: "\(reached) secondes atteintes la dernière fois", bundle: .module)
            : String(localized: "\(reached) répétitions atteintes la dernière fois", bundle: .module)
    }

    /// 2,5 ; 5 ; 1,25 : à la française, sans « ,0 ».
    private static func kilograms(_ value: Double) -> String {
        decimal(value)
    }

    /// 6,5 ; 10 : à la française, sans « ,0 ».
    private static func decimal(_ value: Double) -> String {
        value.formatted(.number.locale(Locale(identifier: "fr_FR")).precision(.fractionLength(0...2)))
    }
}
