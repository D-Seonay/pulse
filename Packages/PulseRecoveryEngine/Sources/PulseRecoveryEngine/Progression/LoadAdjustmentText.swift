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
        if let confirming = confirmation(in: outcomes, name: name, context: context) { return confirming }
        guard let easy = context.easyRPE, outcomes.contains(.easyReps) else { return nil }
        let reason = String(localized: "\(name) : +2 répétitions par série, effort facile (RPE \(decimal(easy)))", bundle: .module)
        return SessionAdjustment(kind: .load, reason: reason, value: 0)
    }

    /// « <Nom> : 12 répétitions à RPE 10 la dernière fois, même charge pour confirmer » : la première série gardée pour
    /// confirmer, `nil` sans elle.
    private static func confirmation(in outcomes: [LoadProgression.Outcome], name: String,
                                     context: LoadProgression.Context) -> SessionAdjustment? {
        for case .confirming(let reachedValue, let effort, let weightKg) in outcomes {
            let reached = context.tracksDuration
                ? String(localized: "\(reachedValue) secondes", bundle: .module)
                : String(localized: "\(reachedValue) répétitions", bundle: .module)
            let rpe = decimal(effort)
            let reason = switch kept(weightKg: weightKg, context: context) {
            case .duration:
                String(localized: "\(name) : \(reached) à RPE \(rpe) la dernière fois, même durée pour confirmer", bundle: .module)
            case .assistance:
                String(localized: "\(name) : \(reached) à RPE \(rpe) la dernière fois, même assistance pour confirmer",
                       bundle: .module)
            case .reps:
                String(localized: "\(name) : \(reached) à RPE \(rpe) la dernière fois, mêmes répétitions pour confirmer",
                       bundle: .module)
            case .load:
                String(localized: "\(name) : \(reached) à RPE \(rpe) la dernière fois, même charge pour confirmer", bundle: .module)
            }
            return SessionAdjustment(kind: .load, reason: reason, value: 0)
        }
        return nil
    }

    /// Ce qu'une série gardée pour confirmer garde : sa durée pour un exercice tenu, ses répétitions sans charge (poids du
    /// corps sans lest, assistance à 0), son assistance, sa charge sinon (lest compris).
    private enum Kept { case duration, reps, assistance, load }

    private static func kept(weightKg: Double?, context: LoadProgression.Context) -> Kept {
        if context.tracksDuration { return .duration }
        if context.loadKind != .external, (weightKg ?? 0) <= 0 { return .reps }
        return context.loadKind == .assisted ? .assistance : .load
    }

    private static func reason(name: String, deltaKg: Double, sets: Int, reached: Int, context: LoadProgression.Context) -> String {
        let delta = weight(deltaKg)
        let change = context.loadKind == .assisted
            ? String(localized: "assistance −\(delta)", bundle: .module)
            : String(localized: "+\(delta)", bundle: .module)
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

    /// « 2,5 kg », « 1,25 kg » : à la française, sans « ,0 », dans l'unité de l'app (« 5 lb », au quart ou au dixième de livre).
    private static func weight(_ kilograms: Double) -> String {
        PulseUnits.current.weight(kilograms, maxFractionDigits: 2)
    }

    /// 6,5 ; 10 : sans « ,0 », à la française en français (« 6.5 » en anglais).
    private static func decimal(_ value: Double) -> String {
        value.formatted(.number.locale(PulseLocale.current).precision(.fractionLength(0...2)))
    }
}
