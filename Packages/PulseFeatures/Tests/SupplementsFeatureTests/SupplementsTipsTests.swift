@testable import SupplementsFeature
import Testing

/// When the long press tip becomes eligible (issue #100).
@Suite struct SupplementsTipsTests {
    /// A supplement to touch is needed: scheduled today or not.
    @Test func archiveTipNeedsASupplement() {
        #expect(!SupplementsTipRules.archive(dueToday: 0, notDueToday: 0))
        #expect(SupplementsTipRules.archive(dueToday: 1, notDueToday: 0))
        #expect(SupplementsTipRules.archive(dueToday: 0, notDueToday: 2))
    }

    /// The long press opens a menu, then a confirmation: the tip does not say it archives at once.
    @Test func theTipDescribesTheMenu() {
        #expect(ArchiveSupplementTip.messageText
                == "Garde le doigt sur un complément pour l'archiver depuis le menu : il quitte la liste, son historique reste.")
    }

    @Test func everySupplementsTipCanBeReviewed() {
        #expect(SupplementsTips.all.map(\.id) == ["pulse.tip.archiveSupplement"])
    }
}
