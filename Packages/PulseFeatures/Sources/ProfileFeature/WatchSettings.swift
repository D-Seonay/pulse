import Foundation

/// Où en est l'Apple Watch de l'utilisateur (spec V2c §4.1) : pas de montre jumelée (la section n'apparaît pas), jumelée sans
/// Pulse, ou jumelée avec Pulse installé.
public enum WatchInstallState: Sendable, Equatable {
    case notPaired, notInstalled, installed
}

/// Ce que les Paramètres lisent et écrivent de la montre : l'état de l'installation et « Ouvrir Pulse sur la montre au début d'une
/// séance ». L'app le fournit (le pont WatchConnectivity et la préférence par appareil) ; le package ne connaît aucun type de l'app.
public protocol WatchSettingsLink: Sendable {
    var installState: WatchInstallState { get }
    /// Vrai par défaut.
    var opensWatchAppOnStart: Bool { get }
    func setOpensWatchAppOnStart(_ on: Bool)
    /// Un événement à chaque changement de jumelage ou d'installation, tant que le flux est suivi.
    func changes() -> AsyncStream<Void>
}
