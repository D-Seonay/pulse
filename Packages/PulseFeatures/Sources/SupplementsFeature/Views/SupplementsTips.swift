import SwiftUI
import TipKit

/// Les astuces de l'écran Compléments (issue #100) : l'appui long qui archive.
public enum SupplementsTips {
    /// Les astuces que « Revoir les astuces » remet en jeu.
    public static var all: [any Tip] { [ArchiveSupplementTip()] }
}

/// Quand l'astuce de l'appui long devient éligible.
enum SupplementsTipRules {
    /// Il faut un complément à toucher, prévu aujourd'hui ou pas.
    static func archive(dueToday: Int, notDueToday: Int) -> Bool {
        dueToday + notDueToday > 0
    }
}

/// Un appui long sur un complément l'archive : il quitte la liste, son historique reste.
struct ArchiveSupplementTip: Tip {
    /// Tenu par l'écran Compléments d'après `SupplementsTipRules.archive` ; en mémoire seulement.
    @Parameter(.transient) static var isEligible: Bool = false

    var id: String { "pulse.tip.archiveSupplement" }

    var title: Text {
        Text(String(localized: "Archive d'un appui long", bundle: .module))
    }

    var message: Text? {
        Text(String(localized: "Garde le doigt sur un complément pour l'archiver : il quitte la liste, son historique reste.",
                    bundle: .module))
    }

    var image: Image? { Image(systemName: "archivebox") }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}
