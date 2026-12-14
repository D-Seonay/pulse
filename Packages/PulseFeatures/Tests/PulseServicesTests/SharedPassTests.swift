import Foundation
import PulseServices
import Testing

/// Le passage d'arrière-plan partagé (#214).
struct SharedPassTests {
    /// Compte les passages ; chacun peut être retenu jusqu'à `release`.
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

    /// Les trois rappels d'une livraison Apple Santé (VFC, FC de repos, sommeil) ne lancent qu'un passage, et chacun revient
    /// une fois ce passage fini : son `completion` est tout de même appelé.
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

    /// Une demande arrivée pendant un passage en attend un autre : le passage en cours a pu lire avant sa nouveauté. Les
    /// demandes arrivées entre-temps partagent ce second passage.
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

    /// Un passage mis en attente pendant qu'un autre tourne ne démarre pas si, à son tour, la condition n'est plus vraie
    /// (l'app revenue au premier plan lit elle-même) ; ses appelants reviennent tout de même.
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
        // La condition redevenue vraie, le passage suivant tourne.
        await allowed.set(true)
        await shared.run()
        #expect(await passes.started == 2)
    }

    private actor Allowed {
        private(set) var value = true
        func set(_ value: Bool) { self.value = value }
    }

    /// Deux demandes éloignées font deux passages.
    @Test func separateRequestsEachRun() async {
        let passes = Passes()
        let shared = SharedPass(delay: .zero) { await passes.run() }
        await shared.run()
        await shared.run()
        #expect(await passes.finished == 2)
    }
}
