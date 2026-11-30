@testable import SupplementsFeature
import Testing

/// Quand l'astuce de l'appui long devient éligible (issue #100).
@Suite struct SupplementsTipsTests {
    /// Il faut un complément à toucher : prévu aujourd'hui ou pas.
    @Test func archiveTipNeedsASupplement() {
        #expect(!SupplementsTipRules.archive(dueToday: 0, notDueToday: 0))
        #expect(SupplementsTipRules.archive(dueToday: 1, notDueToday: 0))
        #expect(SupplementsTipRules.archive(dueToday: 0, notDueToday: 2))
    }

    /// L'appui long ouvre un menu, puis une confirmation : l'astuce ne dit pas qu'il archive d'un coup.
    @Test func theTipDescribesTheMenu() {
        #expect(ArchiveSupplementTip.messageText
                == "Garde le doigt sur un complément pour l'archiver depuis le menu : il quitte la liste, son historique reste.")
    }

    @Test func everySupplementsTipCanBeReviewed() {
        #expect(SupplementsTips.all.map(\.id) == ["pulse.tip.archiveSupplement"])
    }
}
