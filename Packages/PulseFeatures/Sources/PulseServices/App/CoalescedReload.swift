import Foundation

/// Ce qu'un écran appelle après avoir changé des données que d'autres onglets affichent (une séance supprimée ou corrigée, un
/// import Hevy, un check-in) : la racine de l'app y branche la relecture des onglets (#207).
public typealias DataChangeHandler = @MainActor @Sendable () -> Void

/// Une relecture à la fois. Une demande arrivée pendant une relecture est retenue : une seule relecture la suit, quel que soit
/// le nombre de demandes, pour que la dernière écriture soit toujours lue sans relire en double.
@MainActor
public final class CoalescedReload {
    private let reload: @MainActor () async -> Void
    public private(set) var isRunning = false
    /// Une demande arrivée pendant la relecture en cours.
    private var isRequested = false
    /// La relecture en cours ou la dernière finie ; les tests l'attendent.
    public private(set) var task: Task<Void, Never>?

    public init(_ reload: @escaping @MainActor () async -> Void) {
        self.reload = reload
    }

    /// Lance la relecture, ou la retient si une relecture tourne déjà.
    public func request() {
        guard !isRunning else {
            isRequested = true
            return
        }
        isRunning = true
        task = Task { [weak self] in
            repeat {
                self?.isRequested = false
                await self?.reload()
            } while self?.isRequested == true
            self?.isRunning = false
        }
    }
}
