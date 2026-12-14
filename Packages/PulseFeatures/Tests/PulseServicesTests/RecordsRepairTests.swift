import Foundation
import PulseServices
import Synchronization
import Testing

/// Le recalcul complet des records une fois par version de l'app (#214) : la fin de séance ne refait plus que ses exercices,
/// ce recalcul répare les autres (charges au centième de #196, recalcul raté, records venus d'un autre appareil).
struct RecordsRepairTests {
    private struct Failure: Error {}

    /// Compte les recalculs, et peut les faire échouer.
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
        // Une relance de la même version ne recalcule pas non plus.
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
        // Le passage suivant réessaie, et retient la version quand il réussit.
        recompute.setFails(false)
        #expect(await repair.runIfNeeded())
        #expect(recompute.count == 2 && store.repairedVersion == "1.0.7 (8)")
    }

    @Test func anExternalChangeAsksForOneMoreRecompute() async {
        let repair = repair(version: "1.0.7 (8)")
        #expect(await repair.runIfNeeded())
        // Un import iCloud a pu apporter des séances : un recalcul au passage suivant, un seul.
        await repair.noteExternalChange()
        await repair.noteExternalChange()
        #expect(await repair.runIfNeeded())
        #expect(await repair.runIfNeeded() == false)
        #expect(recompute.count == 2)
        // Un échec garde la demande.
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
