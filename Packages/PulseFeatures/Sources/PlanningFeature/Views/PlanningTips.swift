import PulseDesignSystem
import SwiftUI
import TipKit

/// The Planning tips (issue #100): the cells of the month calendar are tapped.
public enum PlanningTips {
    /// The tips that « Revoir les astuces » puts back in play.
    public static var all: [any Tip] { [MonthDayTip()] }

    /// A cell of the month has just been tapped: the tip is no longer shown.
    @MainActor
    static func dayOpened() {
        PulseTips.actionPerformed(MonthDayTip())
    }
}

/// Tapping a cell of the month opens the session done, or goes back to the planned day in « Cette semaine ».
struct MonthDayTip: Tip {
    /// Held by the month screen from `MonthModel.hasSelectableDay`; in memory only.
    @Parameter(.transient) static var isEligible: Bool = false

    var id: String { "pulse.tip.monthDay" }

    var title: Text {
        Text(String(localized: "Touche une case", bundle: .module))
    }

    var message: Text? {
        Text(String(localized: "Un jour fait ouvre sa séance ; un jour prévu cette semaine te ramène à lui dans le planning.",
                    bundle: .module))
    }

    var image: Image? { Image(systemName: "hand.tap") }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}
