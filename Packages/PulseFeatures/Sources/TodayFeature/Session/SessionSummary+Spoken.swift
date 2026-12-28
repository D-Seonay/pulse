import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices

extension SessionSummary {
    /// « 19 séries · ~ 55 min · RPE max 8 »: the visible line of the session card, « 1 série » in the singular.
    var statsText: String {
        if let mixed = mixedParts(spoken: false) { return mixed.joined(separator: " · ") }
        let sets = PulseSpoken.count(setCount, singular: String(localized: "série", bundle: .module),
                                     plural: String(localized: "séries", bundle: .module))
        let duration = String(localized: "~ \(PulseFormat.duration(minutes: estimatedMinutes))", bundle: .module)
        let rpe = PulseFormat.decimal(maxRPE, maxFractionDigits: 1)
        return [sets, duration, String(localized: "RPE max \(rpe)", bundle: .module)].joined(separator: " · ")
    }

    /// « 19 séries, environ 55 minutes, effort perçu maximal 8 sur 10, muscles principaux : pectoraux, triceps, épaules »:
    /// what VoiceOver reads of today's session, in one piece. What is unknown (effort, muscles) is left out.
    var spokenText: String {
        if let mixed = mixedParts(spoken: true) { return mixed.joined(separator: ", ") }
        var parts = [
            PulseSpoken.count(setCount, singular: String(localized: "série", bundle: .module),
                              plural: String(localized: "séries", bundle: .module)),
            String(localized: "environ \(PulseSpoken.duration(seconds: estimatedMinutes * 60))", bundle: .module)
        ]
        if maxRPE > 0 {
            let rpe = PulseFormat.decimal(maxRPE, maxFractionDigits: 1)
            parts.append(String(localized: "effort perçu maximal \(rpe) sur 10", bundle: .module))
        }
        if !topMuscles.isEmpty {
            let names = topMuscles.map { $0.localizedName.lowercased() }.joined(separator: ", ")
            parts.append(String(localized: "muscles principaux : \(names)", bundle: .module))
        }
        return parts.joined(separator: ", ")
    }

    /// A mixed day: « 8 étapes », « ~ 40 min » (« environ 40 minutes » when `spoken`) and « 4 km de course »; `nil` for any
    /// other day. The distance stays metric, like the steps of a mixed day.
    private func mixedParts(spoken: Bool) -> [String]? {
        guard let mixedStepCount else { return nil }
        var parts = [
            PulseSpoken.count(mixedStepCount, singular: String(localized: "étape", bundle: .module),
                              plural: String(localized: "étapes", bundle: .module)),
            spoken ? String(localized: "environ \(PulseSpoken.duration(seconds: estimatedMinutes * 60))", bundle: .module)
                : String(localized: "~ \(PulseFormat.duration(minutes: estimatedMinutes))", bundle: .module)
        ]
        if runMeters > 0 {
            let distance = runMeters >= 1_000
                ? "\((runMeters / 1_000).formatted(.number.locale(PulseLocale.current).precision(.fractionLength(0...1)))) km"
                : "\(Int(runMeters.rounded())) m"
            parts.append(String(localized: "\(distance) de course", bundle: .module))
        }
        return parts
    }
}
