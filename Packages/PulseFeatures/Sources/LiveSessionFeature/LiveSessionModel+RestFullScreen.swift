import Foundation

/// Le minuteur de repos en plein écran (issue #184). Le modèle tient l'état ouvert ou fermé et le dit au téléphone par
/// `RestScreenControl` : l'écran reste allumé tant qu'il est ouvert, et la veille revient à chaque fermeture.
extension LiveSessionModel {
    /// Ouvre le minuteur de repos en plein écran, pendant un repos qui court : l'écran reste allumé jusqu'à la fermeture.
    public func openRestFullScreen() {
        guard !isRestFullScreen, restRemaining(at: environment.now()) != nil else { return }
        isRestFullScreen = true
        environment.restScreen.setPresented(true)
    }

    /// Ferme le plein écran (✕, glissement, fin ou arrêt du repos, séance réduite ou finie) et rend la veille de l'écran.
    public func closeRestFullScreen() {
        guard isRestFullScreen else { return }
        isRestFullScreen = false
        environment.restScreen.setPresented(false)
    }

    /// Passer, −30 s jusqu'à maintenant, une dévalidation ou la Live Activity ont arrêté le repos : le plein écran se ferme.
    func closeRestFullScreenIfRestStopped() {
        if session.rest == nil { closeRestFullScreen() }
    }
}
