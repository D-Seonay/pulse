import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices

/// Une ligne de « Séries par muscle » : le muscle, ses séries pondérées, sa part du plus travaillé (0…1) et s'il fait partie
/// des peu sollicités.
struct MuscleRow: Identifiable, Equatable {
    var muscle: Muscle
    var sets: Double
    var fraction: Double
    var isLow: Bool

    var id: Muscle { muscle }
}

/// La liste de la vue Muscles et la ligne des peu sollicités. Rien n'est recalculé : les séries viennent de
/// `MuscleStats.weights`, les peu sollicités de `MuscleStats.neglected` (la règle des groupes sous 4 séries par semaine).
enum MuscleRows {
    /// Tous les muscles qui ont des séries sur la période, du plus au moins travaillé (à égalité, l'ordre de
    /// `Muscle.allCases`), plus, à zéro, les muscles d'un groupe délaissé sans aucune série. Un muscle est « peu sollicité »
    /// quand il est nommé par un groupe délaissé : ses muscles travaillés, ou tous ses muscles s'il n'en a aucun.
    static func rows(weights: [Muscle: Double], neglected: [NeglectedGroup]) -> [MuscleRow] {
        let low = lowMuscles(neglected)
        let loads = Muscle.allCases.compactMap { muscle -> MuscleLoad? in
            let sets = weights[muscle] ?? 0
            guard sets > 0 || low.contains(muscle) else { return nil }
            return MuscleLoad(muscle: muscle, sets: max(sets, 0))
        }
        let most = loads.map(\.sets).max() ?? 0
        return loads.enumerated()
            .sorted { $0.element.sets != $1.element.sets ? $0.element.sets > $1.element.sets : $0.offset < $1.offset }
            .map(\.element)
            .map { MuscleRow(muscle: $0.muscle, sets: $0.sets, fraction: most > 0 ? $0.sets / most : 0, isLow: low.contains($0.muscle)) }
    }

    /// Les muscles des groupes délaissés : ceux qui ont des séries, ou tout le groupe quand il n'en a aucune.
    static func lowMuscles(_ groups: [NeglectedGroup]) -> Set<Muscle> {
        Set(groups.flatMap { group in
            group.muscles.isEmpty ? Muscle.allCases.filter { MuscleGroup($0) == group.group } : group.muscles.map(\.muscle)
        })
    }

    /// « pectoraux et abdominaux » : les muscles travaillés de chaque groupe délaissé, ou le nom du groupe quand il n'a aucune
    /// série (« jambes »), dans l'ordre des groupes ; `nil` sans groupe délaissé.
    static func lowNames(_ groups: [NeglectedGroup]) -> String? {
        let names = groups.flatMap { group in
            group.muscles.isEmpty ? [inline(group.group.localizedName)] : group.muscles.map { StatsText.inlineName($0.muscle) }
        }
        return names.isEmpty ? nil : names.formatted(.list(type: .and).locale(PulseLocale.current))
    }

    /// « Peu sollicités sur 30 jours : » : la période suit le sélecteur.
    static func lowLead(period: StatsPeriod) -> String {
        String(localized: "Peu sollicités sur \(period.title) :", bundle: .module)
    }

    /// « Peu sollicités sur 30 jours : pectoraux et abdominaux. », la ligne entière.
    static func lowSentence(_ groups: [NeglectedGroup], period: StatsPeriod) -> String? {
        lowNames(groups).map { "\(lowLead(period: period)) \($0)." }
    }

    /// « Pectoraux, 12 séries, peu sollicité » : la ligne dite par VoiceOver, sans dépendre de la couleur de la barre.
    static func spoken(_ row: MuscleRow) -> String {
        let sets = StatsText.setsText(row.sets)
        return row.isLow
            ? String(localized: "\(row.muscle.localizedName), \(sets), peu sollicité", bundle: .module)
            : "\(row.muscle.localizedName), \(sets)"
    }

    private static func inline(_ name: String) -> String {
        name.prefix(1).lowercased() + name.dropFirst()
    }
}
