import Foundation
import Testing

@testable import PulseDesignSystem

/// The « Revoir les astuces » flag: set by the setting, read and cleared at the next launch (issue #100).
@Suite struct TipsResetFlagTests {
    /// Separate, empty defaults for each test.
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

    /// The store is reset only once: the next launch does not do it again.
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
