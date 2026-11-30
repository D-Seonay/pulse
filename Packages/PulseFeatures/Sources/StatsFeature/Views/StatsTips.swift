import PulseDesignSystem
import PulseServices
import SwiftUI
import TipKit

/// Les astuces des Stats (issue #100) : le doigt sur un graphique, puis les records qui se touchent et se partagent.
public enum StatsTips {
    /// Un geste que montre une astuce des Stats.
    enum Gesture {
        /// Toucher ou glisser sur un graphique.
        case selectChart
        /// Toucher un record, qui ouvre la progression de l'exercice.
        case openRecord
    }

    /// Les astuces que « Revoir les astuces » remet en jeu.
    public static var all: [any Tip] { [ChartSelectionTip(), RecordsTip()] }

    /// L'astuce qui explique `gesture`.
    static func tip(for gesture: Gesture) -> any Tip {
        switch gesture {
        case .selectChart: ChartSelectionTip()
        case .openRecord: RecordsTip()
        }
    }

    /// Le geste vient d'être fait : son astuce ne se montre plus.
    @MainActor
    static func performed(_ gesture: Gesture) {
        PulseTips.actionPerformed(tip(for: gesture))
    }
}

/// Quand les astuces des Stats deviennent éligibles. L'écran en montre une au plus par ouverture.
enum StatsTipRules {
    /// Le doigt sur un graphique : sur Charge ou Biométrie, dès qu'une courbe a deux points à choisir.
    static func chartSelection(view: StatsView, longestSeries: Int) -> Bool {
        (view == .load || view == .biometry) && longestSeries >= 2
    }

    /// Le nombre de points de la plus longue courbe de la vue, ceux que le doigt peut choisir ; 0 hors Charge et Biométrie.
    static func longestSeries(_ snapshot: StatsSnapshot, view: StatsView) -> Int {
        switch view {
        case .load:
            max(snapshot.load.ratioPoints.count, snapshot.load.bars.count)
        case .biometry:
            max(snapshot.biometry.hrvPoints.count, snapshot.biometry.restingPoints.count, snapshot.biometry.sleepPoints.count)
        case .muscles, .attendance, .sessions, .records:
            0
        }
    }

    /// Toucher ou garder le doigt sur un record : sur la vue Records, dès qu'une ligne de force ou un record récent existe.
    static func records(view: StatsView, rows: Int) -> Bool {
        view == .records && rows > 0
    }

    /// Les lignes de records qui s'ouvrent d'une touche : les records de force et les records récents.
    static func recordRows(_ records: RecordStats) -> Int {
        records.strength.count + records.recent.reduce(0) { $0 + $1.lines.count }
    }
}

/// Ce que la vue affichée rend éligible.
struct StatsTipEligibility: Equatable {
    var chart: Bool
    var records: Bool
}

/// Toucher ou glisser sur un graphique écrit la date et les valeurs du point le plus proche.
struct ChartSelectionTip: Tip {
    /// Tenu par l'écran Stats d'après `StatsTipRules.chartSelection` ; en mémoire seulement.
    @Parameter(.transient) static var isEligible: Bool = false

    var id: String { "pulse.tip.chartSelection" }

    var title: Text {
        Text(String(localized: "Glisse le doigt sur un graphique", bundle: .module))
    }

    var message: Text? {
        Text(String(localized: "La date et les valeurs du point touché s'affichent au-dessus de la courbe.", bundle: .module))
    }

    var image: Image? { Image(systemName: "hand.point.up.left") }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

/// Toucher un record ouvre la progression de l'exercice ; un appui long sur un record de force ou de course le partage.
struct RecordsTip: Tip {
    /// Tenu par l'écran Stats d'après `StatsTipRules.records` ; en mémoire seulement.
    @Parameter(.transient) static var isEligible: Bool = false

    var id: String { "pulse.tip.records" }

    var title: Text {
        Text(String(localized: "Touche un record", bundle: .module))
    }

    var message: Text? {
        Text(String(localized: """
            Il ouvre la progression de l'exercice. Garde le doigt sur un record de force ou de course pour le partager.
            """, bundle: .module))
    }

    var image: Image? { Image(systemName: "trophy") }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}
