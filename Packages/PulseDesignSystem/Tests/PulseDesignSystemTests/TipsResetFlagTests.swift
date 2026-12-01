import Foundation
import Testing

@testable import PulseDesignSystem

/// Le drapeau de « Revoir les astuces » : posé par le réglage, lu et effacé au lancement suivant (issue #100).
@Suite struct TipsResetFlagTests {
    /// Des réglages à part, vides, pour chaque test.
    private func emptyDefaults() -> UserDefaults {
        let name = "pulse.tests.tipsReset.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func noResetIsPendingByDefault() {
        let flag = TipsResetFlag(defaults: emptyDefaults())
        #expect(!flag.isPending)
        #expect(!flag.consume())
    }

    @Test func aReviewAsksForAResetAtTheNextLaunch() {
        let defaults = emptyDefaults()
        TipsResetFlag(defaults: defaults).request()
        let nextLaunch = TipsResetFlag(defaults: defaults)
        #expect(nextLaunch.isPending)
        #expect(nextLaunch.consume())
    }

    /// Le magasin n'est remis à zéro qu'une fois : le lancement d'après ne le refait pas.
    @Test func theResetHappensOnlyOnce() {
        let defaults = emptyDefaults()
        TipsResetFlag(defaults: defaults).request()
        let launch = TipsResetFlag(defaults: defaults)
        #expect(launch.consume())
        #expect(!launch.consume())
        let laterLaunch = TipsResetFlag(defaults: defaults)
        #expect(!laterLaunch.isPending)
        #expect(!laterLaunch.consume())
    }
}
