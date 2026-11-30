import PulseDesignSystem
import SwiftUI
import TipKit

/// Les astuces du Planning (issue #100) : les cases du calendrier du mois se touchent.
public enum PlanningTips {
    /// Les astuces que « Revoir les astuces » remet en jeu.
    public static var all: [any Tip] { [MonthDayTip()] }

    /// Une case du mois vient d'être touchée : l'astuce ne se montre plus.
    @MainActor
    static func dayOpened() {
        PulseTips.actionPerformed(MonthDayTip())
    }
}

/// Toucher une case du mois ouvre la séance faite, ou revient au jour prévu dans « Cette semaine ».
struct MonthDayTip: Tip {
    /// Tenu par l'écran du mois d'après `MonthModel.hasSelectableDay` ; en mémoire seulement.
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
