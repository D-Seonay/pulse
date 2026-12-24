import Foundation
import PulseServices
import Testing

/// The shared background run (#214).
struct SharedPassTests {
    /// Counts the runs; each one can be held until `release`.
    private actor Passes {
        private(set) var started = 0
        private(set) var finished = 0
        private var gate: CheckedContinuation<Void, Never>?
        private var holds = false

        func hold() { holds = true }

        func run() async {
            started += 1
            if holds { await withCheckedContinuation { gate = $0 } }
            finished += 1
        }

        func release() {
            holds = false
            gate?.resume()
            gate = nil
        }
    }

    /// The three callbacks of an Apple Health delivery (HRV, resting heart rate, sleep) start only one run, and each returns
    /// once that run is done: its `completion` is still called.
    @Test func threeCloseRequestsShareOnePass() async {
        let passes = Passes()
        let shared = SharedPass(delay: .milliseconds(50)) { await passes.run() }
        let finishedAtReturn = await withTaskGroup(of: Int.self) { group in
            for _ in 0..<3 { group.addTask { await shared.run(); return await passes.finished } }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(await passes.started == 1)
        #expect(finishedAtReturn == [1, 1, 1])
    }

    /// A request that arrives during a run waits for another: the current run may have read before its news. The
    /// requests that arrived in the meantime share this second run.
    @Test func requestsDuringAPassShareTheNextOne() async {
        let passes = Passes()
        let shared = SharedPass(delay: .zero) { await passes.run() }
        await passes.hold()
        let first = Task { await shared.run() }
        while await passes.started == 0 { await Task.yield() }
        let later = (0..<3).map { _ in Task { await shared.run(); return await passes.finished } }
        try? await Task.sleep(for: .milliseconds(30))
        #expect(await passes.started == 1)
        await passes.release()
        await first.value
        for task in later { #expect(await task.value == 2) }
        #expect(await passes.started == 2)
    }

    /// A run queued while another is running does not start if, in its turn, the condition no longer holds
    /// (the app back in the foreground reads by itself); its callers still return.
    @Test func aWaitingPassIsSkippedWhenItsConditionNoLongerHolds() async {
        let passes = Passes()
        let allowed = Allowed()
        let shared = SharedPass(delay: .zero, shouldRun: { await allowed.value }, operation: { await passes.run() })
        await passes.hold()
        let first = Task { await shared.run() }
        while await passes.started == 0 { await Task.yield() }
        let second = Task { await shared.run() }
        try? await Task.sleep(for: .milliseconds(20))
        await allowed.set(false)
        await passes.release()
        await first.value
        await second.value
        #expect(await passes.started == 1)
        // With the condition true again, the next run goes.
        await allowed.set(true)
        await shared.run()
        #expect(await passes.started == 2)
    }

    private actor Allowed {
        private(set) var value = true
        func set(_ value: Bool) { self.value = value }
    }

    /// Two requests far apart make two runs.
    @Test func separateRequestsEachRun() async {
        let passes = Passes()
        let shared = SharedPass(delay: .zero) { await passes.run() }
        await shared.run()
        await shared.run()
        #expect(await passes.finished == 2)
    }
}
