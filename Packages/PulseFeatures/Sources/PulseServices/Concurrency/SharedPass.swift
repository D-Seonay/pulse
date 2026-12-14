import Foundation

/// Un passage partagé : plusieurs demandes rapprochées n'en lancent qu'un. Une livraison Apple Santé rappelle une fois par type
/// observé (VFC, FC de repos, sommeil), presque au même instant : sans partage, trois passages du jour complets s'enchaînaient
/// (#214). Une demande rejoint le passage qui n'a pas encore commencé ; s'il a déjà commencé, il a pu lire avant la nouveauté
/// qu'elle annonce, et elle attend alors le suivant, que partagent toutes les demandes arrivées entre-temps. Chaque appelant
/// revient quand un passage commencé après sa demande est fini.
public actor SharedPass {
    private let delay: Duration
    private let shouldRun: @Sendable () async -> Bool
    private let operation: @Sendable () async -> Void
    /// Le passage qui attend son tour : pas encore commencé, il se partage.
    private var waiting: Task<Void, Never>?
    /// Le dernier passage commencé ; le suivant attend sa fin.
    private var running: Task<Void, Never>?

    /// `delay` : le temps laissé aux demandes rapprochées pour rejoindre le passage avant qu'il ne commence. `shouldRun` est
    /// relu au moment où le passage commence, pas à la demande : un passage resté en attente derrière un autre ne tourne pas si
    /// sa raison d'être a disparu entre-temps (l'app revenue au premier plan). Ses appelants reviennent tout de même.
    public init(delay: Duration = .milliseconds(300), shouldRun: @escaping @Sendable () async -> Bool = { true },
                operation: @escaping @Sendable () async -> Void) {
        self.delay = delay
        self.shouldRun = shouldRun
        self.operation = operation
    }

    /// Demande un passage et attend sa fin.
    public func run() async {
        await pending().value
    }

    private func pending() -> Task<Void, Never> {
        if let waiting { return waiting }
        let previous = running
        let task = Task { [delay, shouldRun, operation] in
            await previous?.value
            // Une attente interrompue ne retient pas le passage.
            try? await Task.sleep(for: delay)
            self.begin()
            guard await shouldRun() else { return }
            await operation()
        }
        waiting = task
        return task
    }

    /// Le passage commence : les demandes suivantes en attendront un autre.
    private func begin() {
        running = waiting
        waiting = nil
    }
}
