import Foundation
import PulseServices
import Testing

@MainActor
struct CoalescedReloadTests {
    /// Compte les relectures et peut suspendre la prochaine.
    @MainActor
    final class Counter {
        var reloads = 0
        var holdsNext = false
        var held: CheckedContinuation<Void, Never>?

        func reload() async {
            reloads += 1
            if holdsNext {
                holdsNext = false
                await withCheckedContinuation { held = $0 }
            }
        }

        func release() {
            held?.resume()
            held = nil
        }

        /// Faux si aucune relecture ne s'est suspendue après un nombre borné de tours.
        func waitUntilHeld() async -> Bool {
            var polls = 0
            while held == nil {
                polls += 1
                guard polls < 10_000 else { return false }
                await Task.yield()
            }
            return true
        }
    }

    @Test func aRequestReloadsOnce() async {
        let counter = Counter()
        let reload = CoalescedReload { await counter.reload() }
        #expect(reload.task == nil && !reload.isRunning)

        reload.request()
        #expect(reload.isRunning)
        await reload.task?.value
        #expect(counter.reloads == 1 && !reload.isRunning)

        reload.request()
        await reload.task?.value
        #expect(counter.reloads == 2, "Une demande après la fin relit de nouveau")
    }

    @Test func requestsDuringAReloadAreWorthOneMore() async {
        let counter = Counter()
        counter.holdsNext = true
        let reload = CoalescedReload { await counter.reload() }
        reload.request()
        guard await counter.waitUntilHeld() else {
            Issue.record("La relecture ne s'est jamais suspendue")
            return
        }

        // Trois écritures pendant la relecture : elle a pu lire avant elles, une relecture les suit, une seule.
        reload.request()
        reload.request()
        reload.request()
        #expect(counter.reloads == 1)
        counter.release()
        await reload.task?.value

        #expect(counter.reloads == 2)
        #expect(!reload.isRunning)
    }
}
