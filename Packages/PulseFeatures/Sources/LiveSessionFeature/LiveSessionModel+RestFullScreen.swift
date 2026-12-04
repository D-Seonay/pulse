import Foundation

/// Le minuteur de repos en plein écran (issue #184). Le modèle tient la demande d'ouverture (`isRestFullScreen`), que la vue
/// présente ; la veille de l'écran et l'orientation (`RestScreenControl`) suivent le plein écran réellement affiché, de son
/// apparition à sa disparition. Une demande jamais affichée (une autre présentation en cours) ne change donc rien au téléphone,
/// et un plein écran encore affiché après la fin de la demande garde l'écran allumé jusqu'à ce qu'il parte.
extension LiveSessionModel {
    /// Le temps de repos qu'il faut encore pour ouvrir : en deçà, le repos finirait pendant l'animation d'ouverture.
    static let minimumRestForFullScreen: TimeInterval = 1
    /// Le temps au bout duquel une demande jamais affichée est tenue pour perdue (une autre présentation commençait).
    static let lostRequestDelay: TimeInterval = 1

    /// Ouvre le minuteur de repos en plein écran, pendant un repos qui court encore au moins une seconde. Un second toucher
    /// pendant l'animation d'ouverture ne fait rien ; une demande perdue (une seconde sans affichage) est retirée puis refaite
    /// au tour suivant, pour que SwiftUI voie faux puis vrai et présente.
    public func openRestFullScreen() {
        let now = environment.now()
        guard !isRestScreenShown, let remaining = restRemaining(at: now),
              remaining >= Self.minimumRestForFullScreen else { return }
        guard isRestFullScreen else {
            isRestFullScreen = true
            restFullScreenRequestedAt = now
            return
        }
        guard let requestedAt = restFullScreenRequestedAt,
              now.timeIntervalSince(requestedAt) >= Self.lostRequestDelay else { return }
        isRestFullScreen = false
        restFullScreenReopen?.cancel()
        restFullScreenReopen = Task { [weak self] in
            guard let self, !Task.isCancelled, !self.isRestFullScreen else { return }
            self.openRestFullScreen()
        }
    }

    /// Retire la demande (✕, glissement, fin ou arrêt du repos, séance réduite ou finie) : la vue se ferme, et la veille
    /// revient à sa disparition.
    public func closeRestFullScreen() {
        restFullScreenReopen?.cancel()
        restFullScreenReopen = nil
        restFullScreenRequestedAt = nil
        isRestFullScreen = false
    }

    /// Le plein écran vient d'apparaître : l'écran reste allumé et le paysage est permis.
    func restFullScreenDidAppear() {
        guard !isRestScreenShown else { return }
        isRestScreenShown = true
        environment.restScreen.setPresented(true)
    }

    /// Le plein écran a disparu, par le modèle ou par `dismiss()` : la veille et le portrait reviennent, et la demande retombe
    /// pour que l'ouverture suivante marche.
    func restFullScreenDidDisappear() {
        closeRestFullScreen()
        guard isRestScreenShown else { return }
        isRestScreenShown = false
        environment.restScreen.setPresented(false)
    }

    /// Passer, −30 s jusqu'à maintenant, une dévalidation ou la Live Activity ont arrêté le repos : le plein écran se ferme.
    func closeRestFullScreenIfRestStopped() {
        if session.rest == nil { closeRestFullScreen() }
    }
}
