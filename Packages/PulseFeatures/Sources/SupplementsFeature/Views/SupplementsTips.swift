import PulseDesignSystem
import PulseDomain
import SwiftUI
import TipKit

/// Les astuces de l'écran Compléments (issue #100) : l'appui long qui archive.
public enum SupplementsTips {
    /// Les astuces que « Revoir les astuces » remet en jeu.
    public static var all: [any Tip] { [ArchiveSupplementTip()] }

    /// Un archivage vient d'être demandé : l'astuce de l'appui long ne se montre plus.
    @MainActor
    static func archivePerformed() {
        PulseTips.actionPerformed(ArchiveSupplementTip())
    }
}

/// Quand l'astuce de l'appui long devient éligible.
enum SupplementsTipRules {
    /// Il faut un complément à toucher, prévu aujourd'hui ou pas.
    static func archive(dueToday: Int, notDueToday: Int) -> Bool {
        dueToday + notDueToday > 0
    }
}

/// Un appui long sur un complément ouvre un menu « Archiver », puis une confirmation : il quitte la liste, son historique reste.
struct ArchiveSupplementTip: Tip {
    /// Tenu par l'écran Compléments d'après `SupplementsTipRules.archive` ; en mémoire seulement.
    @Parameter(.transient) static var isEligible: Bool = false

    var id: String { "pulse.tip.archiveSupplement" }

    var title: Text {
        Text(String(localized: "Archive d'un appui long", bundle: .module))
    }

    var message: Text? {
        Text(Self.messageText)
    }

    /// Le geste tel qu'il est : l'appui long ouvre un menu, et « Archiver » y est.
    static var messageText: String {
        String(localized: """
            Garde le doigt sur un complément pour l'archiver depuis le menu : il quitte la liste, son historique reste.
            """, bundle: .module)
    }

    var image: Image? { Image(systemName: "archivebox") }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}

extension View {
    /// L'astuce de l'appui long sur l'écran Compléments : éligible tant que l'écran est là et qu'un complément est listé. Le
    /// paramètre garde sa valeur tout le lancement : l'écran quitté, elle ne l'est plus. Un archivage demandé (menu, action
    /// VoiceOver, ligne) montre que le geste est connu : elle ne se montre plus.
    func archiveTip(isEligible: Bool, archiving: Supplement.ID?) -> some View {
        onAppear { ArchiveSupplementTip.isEligible = isEligible }
            .onChange(of: isEligible) { ArchiveSupplementTip.isEligible = isEligible }
            .onDisappear { ArchiveSupplementTip.isEligible = false }
            .onChange(of: archiving) { _, id in
                if id != nil { SupplementsTips.archivePerformed() }
            }
    }
}
