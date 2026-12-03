import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

extension RecapView {
    /// Une tuile du bilan, avec le nom et la valeur que VoiceOver en dit.
    enum Stat {
        case duration(minutes: Int)
        case tonnage(kg: Double)
        case sets(Int)
        case records(Int)
    }

    /// « Nouveau record ! Développé couché : 72,5 kilos, nouveau record de charge », « 3 nouveaux records ! … » (le premier
    /// seulement : les autres sont dans la carte) ; `nil` sans record.
    nonisolated static func recordsAnnouncement(_ records: [BeatenRecord]) -> String? {
        guard let first = records.first else { return nil }
        let lead = records.count == 1
            ? String(localized: "Nouveau record !", bundle: .module)
            : String(localized: "\(records.count) nouveaux records !", bundle: .module)
        return String(localized: "\(lead) \(first.spokenText)", bundle: .module)
    }

    /// Le nom et la valeur dits d'une tuile : « Durée, 55 minutes », « Tonnage, 12 450 kilos », « Séries, 14 séries »,
    /// « Records, 2 ».
    nonisolated static func statSpoken(_ stat: Stat) -> (name: String, value: String) {
        switch stat {
        case .duration(let minutes):
            (String(localized: "Durée", bundle: .module), PulseSpoken.duration(seconds: minutes * 60))
        case .tonnage(let kg):
            (String(localized: "Tonnage", bundle: .module), LiveHeader.tonnageSpokenText(kg: kg))
        case .sets(let count):
            (String(localized: "Séries", bundle: .module),
             PulseSpoken.count(count, singular: String(localized: "série", bundle: .module),
                               plural: String(localized: "séries", bundle: .module)))
        case .records(let count):
            (recordsTitle(count), "\(count)")
        }
    }

    /// « Objectifs atteints : 4/5 exercices », « … : 1/1 exercice » ; `nil` sans exercice qui ait un objectif.
    nonisolated static func goalsText(_ tally: GoalTally) -> String? {
        guard !tally.isEmpty else { return nil }
        return PulseLocale.takesSingular(Double(tally.total))
            ? String(localized: "Objectifs atteints : \(tally.reached)/\(tally.total) exercice", bundle: .module)
            : String(localized: "Objectifs atteints : \(tally.reached)/\(tally.total) exercices", bundle: .module)
    }

    /// « Objectifs atteints : 4 exercices sur 5 », « … : 1 exercice sur 2 » : le singulier va jusqu'à 1.
    nonisolated static func goalsSpoken(_ tally: GoalTally) -> String? {
        guard !tally.isEmpty else { return nil }
        return PulseLocale.takesSingular(Double(tally.reached))
            ? String(localized: "Objectifs atteints : \(tally.reached) exercice sur \(tally.total)", bundle: .module)
            : String(localized: "Objectifs atteints : \(tally.reached) exercices sur \(tally.total)", bundle: .module)
    }
}

extension RecapView {
    /// La FC de la montre, sous les tuiles : une ligne, lue en entier par VoiceOver.
    func heartRateLine(_ text: String, spoken: String?) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "heart.fill").accessibilityHidden(true)
        }
        .font(.footnote)
        .foregroundStyle(PulsePalette.text2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? text)
    }
}
