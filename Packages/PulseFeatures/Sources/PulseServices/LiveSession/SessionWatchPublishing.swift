import Foundation
import PulseWatchLink

/// La séance en direct vue par l'Apple Watch (spec V2c §5.1) : une seconde vue du même état, à côté de la Live Activity.
/// Implémenté par l'app au-dessus de WatchConnectivity ; `ActiveSessionService` est le seul à l'appeler.
public protocol SessionWatchPublishing: Sendable {
    /// Début d'une séance en direct : ouvre l'app montre si le réglage le permet, puis publie l'état.
    func start(_ state: WatchSessionState) async
    func update(_ state: WatchSessionState) async
    /// Plus de séance (fin, abandon, snapshot illisible, effacement) : publie l'état final seul, qui porte la fin ; `.state(nil)`
    /// seul quand il n'y a pas d'état final.
    func end(_ finalState: WatchSessionState?) async
}

/// Sans montre : ne fait rien. C'est la valeur par défaut du service.
public struct NoWatch: SessionWatchPublishing {
    public init() {}

    public func start(_ state: WatchSessionState) async {}
    public func update(_ state: WatchSessionState) async {}
    public func end(_ finalState: WatchSessionState?) async {}
}

/// Doublure qui garde les appels reçus, dans l'ordre.
public actor StubSessionWatchPublisher: SessionWatchPublishing {
    public enum Call: Sendable, Equatable {
        case start(WatchSessionState)
        case update(WatchSessionState)
        case end(WatchSessionState?)
    }

    public private(set) var calls: [Call] = []

    public init() {}

    /// Les états publiés, départ et mises à jour, dans l'ordre.
    public var states: [WatchSessionState] {
        calls.compactMap { call in
            switch call {
            case let .start(state), let .update(state): state
            case .end: nil
            }
        }
    }

    public func start(_ state: WatchSessionState) async {
        calls.append(.start(state))
    }

    public func update(_ state: WatchSessionState) async {
        calls.append(.update(state))
    }

    public func end(_ finalState: WatchSessionState?) async {
        calls.append(.end(finalState))
    }
}
