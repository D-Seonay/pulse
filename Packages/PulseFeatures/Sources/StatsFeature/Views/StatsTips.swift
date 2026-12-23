import PulseDesignSystem
import PulseServices
import SwiftUI
import TipKit

/// The Stats tips (issue #100): a finger on a chart, then the records that can be touched and shared.
public enum StatsTips {
    /// A gesture that a Stats tip shows.
    enum Gesture {
        /// Touch or drag on a chart.
        case selectChart
        /// Touch a record, which opens the progression of the exercise.
        case openRecord
    }

    /// The tips that « Revoir les astuces » puts back in play.
    public static var all: [any Tip] { [ChartSelectionTip(), RecordsTip()] }

    /// The tip that explains `gesture`.
    static func tip(for gesture: Gesture) -> any Tip {
        switch gesture {
        case .selectChart: ChartSelectionTip()
        case .openRecord: RecordsTip()
        }
    }

    /// The gesture was just made: its tip no longer shows.
    @MainActor
    static func performed(_ gesture: Gesture) {
        PulseTips.actionPerformed(tip(for: gesture))
    }
}

/// When the Stats tips become eligible. The screen shows at most one per opening.
enum StatsTipRules {
    /// A finger on a chart: on Load or Biometrics, as soon as a curve has two points to choose from.
    static func chartSelection(view: StatsView, longestSeries: Int) -> Bool {
        (view == .load || view == .biometry) && longestSeries >= 2
    }

    /// The number of points of the longest curve of the view, those the finger can choose; 0 outside Load and Biometrics.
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

    /// Touch or hold a record: on the Records view, as soon as a strength row or a recent record exists.
    static func records(view: StatsView, rows: Int) -> Bool {
        view == .records && rows > 0
    }

    /// The record rows that open with a touch: strength records and recent records.
    static func recordRows(_ records: RecordStats) -> Int {
        records.strength.count + records.recent.reduce(0) { $0 + $1.lines.count }
    }
}

/// What the displayed view makes eligible.
struct StatsTipEligibility: Equatable {
    var chart: Bool
    var records: Bool
}

/// Touching or dragging on a chart writes the date and values of the nearest point.
struct ChartSelectionTip: Tip {
    /// Set by the Stats screen from `StatsTipRules.chartSelection`; in memory only.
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

/// Touching a record opens the progression of the exercise; a long press on a strength or run record shares it.
struct RecordsTip: Tip {
    /// Set by the Stats screen from `StatsTipRules.records`; in memory only.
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
