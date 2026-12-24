import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices

/// A row of « Séries par muscle »: the muscle, its weighted sets, its share of the most worked one (0…1) and whether it is part
/// of the under-worked ones.
struct MuscleRow: Identifiable, Equatable {
    var muscle: Muscle
    var sets: Double
    var fraction: Double
    var isLow: Bool

    var id: Muscle { muscle }
}

/// The list of the Muscles view and the under-worked line. Nothing is recomputed: the sets come from
/// `MuscleStats.weights`, the under-worked ones from `MuscleStats.neglected` (the rule of groups under 4 sets per week).
enum MuscleRows {
    /// All the muscles that have sets over the period, from most to least worked (on a tie, the order of
    /// `Muscle.allCases`), plus, at zero, the muscles of a neglected group without any set. A muscle is « peu sollicité »
    /// when it is named by a neglected group: its worked muscles, or all its muscles if it has none.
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

    /// The muscles of the neglected groups: those that have sets, or the whole group when it has none.
    static func lowMuscles(_ groups: [NeglectedGroup]) -> Set<Muscle> {
        Set(groups.flatMap { group in
            group.muscles.isEmpty ? Muscle.allCases.filter { MuscleGroup($0) == group.group } : group.muscles.map(\.muscle)
        })
    }

    /// « pectoraux et abdominaux »: the worked muscles of each neglected group, or the group name when it has no
    /// sets (« jambes »), in group order; `nil` without a neglected group.
    static func lowNames(_ groups: [NeglectedGroup]) -> String? {
        let names = groups.flatMap { group in
            group.muscles.isEmpty ? [inline(group.group.localizedName)] : group.muscles.map { StatsText.inlineName($0.muscle) }
        }
        return names.isEmpty ? nil : names.formatted(.list(type: .and).locale(PulseLocale.current))
    }

    /// « Peu sollicités sur 30 jours : »: the period follows the selector.
    static func lowLead(period: StatsPeriod) -> String {
        String(localized: "Peu sollicités sur \(period.title) :", bundle: .module)
    }

    /// « Peu sollicités sur 30 jours : pectoraux et abdominaux. », the whole line.
    static func lowSentence(_ groups: [NeglectedGroup], period: StatsPeriod) -> String? {
        lowNames(groups).map { "\(lowLead(period: period)) \($0)." }
    }

    /// « Pectoraux, 12 séries, peu sollicité »: the line spoken by VoiceOver, without depending on the bar color.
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
