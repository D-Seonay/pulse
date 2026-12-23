import Foundation
import PulseServices
import Synchronization
import Testing

/// The full recompute of the records once per app version (#214): the end of a session redoes only its exercises, this
/// recompute repairs the others (loads to the hundredth from #196, failed recompute, records coming from another device).
struct RecordsRepairTests {
    private struct Failure: Error {}

    /// Counts the recomputes, and can make them fail.
    private final class Recompute: Sendable {
        private let state = Mutex((count: 0, fails: false))
        var count: Int { state.withLock { $0.count } }

        func setFails(_ fails: Bool) { state.withLock { $0.fails = fails } }

        func run() throws {
            let fails = state.withLock { state in
                state.count += 1
                return state.fails
            }
            if fails { throw Failure() }
        }
    }

    private let recompute = Recompute()
    private let store = InMemoryRecordsRepairStore()

    private func repair(version: String) -> RecordsRepair {
        let recompute = recompute
        return RecordsRepair(store: store, appVersion: version) { try recompute.run() }
    }

    @Test func theRecomputeRunsOncePerVersion() async {
        let first = repair(version: "1.0.7 (8)")
        #expect(await first.runIfNeeded())
        #expect(await first.runIfNeeded() == false)
        // A relaunch of the same version does not recompute either.
        #expect(await repair(version: "1.0.7 (8)").runIfNeeded() == false)
        #expect(recompute.count == 1 && store.repairedVersion == "1.0.7 (8)")
    }

    @Test func theNextVersionRecomputesAgain() async {
        #expect(await repair(version: "1.0.7 (8)").runIfNeeded())
        #expect(await repair(version: "1.0.8 (1)").runIfNeeded())
        #expect(recompute.count == 2 && store.repairedVersion == "1.0.8 (1)")
    }

    @Test func aFailureDoesNotRecordTheVersion() async {
        let repair = repair(version: "1.0.7 (8)")
        recompute.setFails(true)
        #expect(await repair.runIfNeeded() == false)
        #expect(store.repairedVersion == nil)
        // The next run tries again, and remembers the version when it succeeds.
        recompute.setFails(false)
        #expect(await repair.runIfNeeded())
        #expect(recompute.count == 2 && store.repairedVersion == "1.0.7 (8)")
    }

    @Test func anExternalChangeAsksForOneMoreRecompute() async {
        let repair = repair(version: "1.0.7 (8)")
        #expect(await repair.runIfNeeded())
        // An iCloud import may have brought sessions: a recompute at the next run, just one.
        await repair.noteExternalChange()
        await repair.noteExternalChange()
        #expect(await repair.runIfNeeded())
        #expect(await repair.runIfNeeded() == false)
        #expect(recompute.count == 2)
        // A failure keeps the request.
        await repair.noteExternalChange()
        recompute.setFails(true)
        #expect(await repair.runIfNeeded() == false)
        recompute.setFails(false)
        #expect(await repair.runIfNeeded())
    }

    @Test func theVersionIsKeptInThePreferences() {
        let suite = "RecordsRepairTests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = UserDefaultsRecordsRepairStore(suiteName: suite)
        #expect(store.repairedVersion == nil)
        store.setRepairedVersion("1.0.7 (8)")
        #expect(UserDefaultsRecordsRepairStore(suiteName: suite).repairedVersion == "1.0.7 (8)")
    }
}
