import PulseDesignSystem
import PulseDomain
import SwiftUI
import TipKit

/// The Supplements screen tips (issue #100): the long press that archives.
public enum SupplementsTips {
    /// The tips that « Revoir les astuces » puts back in play.
    public static var all: [any Tip] { [ArchiveSupplementTip()] }

    /// An archiving was just requested: the long-press tip no longer shows.
    @MainActor
    static func archivePerformed() {
        PulseTips.actionPerformed(ArchiveSupplementTip())
    }
}

/// When the long-press tip becomes eligible.
enum SupplementsTipRules {
    /// A supplement to touch is needed, due today or not.
    static func archive(dueToday: Int, notDueToday: Int) -> Bool {
        dueToday + notDueToday > 0
    }
}

/// A long press on a supplement opens an « Archiver » menu, then a confirmation: it leaves the list, its history stays.
struct ArchiveSupplementTip: Tip {
    /// Held by the Supplements screen from `SupplementsTipRules.archive`; in memory only.
    @Parameter(.transient) static var isEligible: Bool = false

    var id: String { "pulse.tip.archiveSupplement" }

    var title: Text {
        Text(String(localized: "Archive d'un appui long", bundle: .module))
    }

    var message: Text? {
        Text(Self.messageText)
    }

    /// The gesture as it is: the long press opens a menu, and « Archiver » is in it.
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
    /// The long-press tip on the Supplements screen: eligible as long as the screen is there and a supplement is listed. The
    /// parameter keeps its value for the whole launch: once the screen is left, it no longer is. A requested archiving (menu,
    /// VoiceOver action, row) shows that the gesture is known: the tip no longer shows.
    func archiveTip(isEligible: Bool, archiving: Supplement.ID?) -> some View {
        onAppear { ArchiveSupplementTip.isEligible = isEligible }
            .onChange(of: isEligible) { ArchiveSupplementTip.isEligible = isEligible }
            .onDisappear { ArchiveSupplementTip.isEligible = false }
            .onChange(of: archiving) { _, id in
                if id != nil { SupplementsTips.archivePerformed() }
            }
    }
}
