import Foundation

/// Ce qu'un départ du suivi de localisation fait de la session d'arrière-plan (`CLBackgroundActivitySession`) qui garde la
/// course écran verrouillé (#279). D'après CoreLocation, une nouvelle session ne devient active qu'au premier plan, l'app en
/// usage direct ; une session active continue en arrière-plan, et une fois fermée elle ne revient jamais. Le GPS relancé en
/// pleine course, souvent écran verrouillé, garde donc la session qui tient la course : il ne relance que les mises à jour de
/// position. En créer une autre là ne l'activerait pas, et fermer l'ancienne laisserait iOS suspendre l'app.
public enum RunBackgroundSessionStep: Sendable, Equatable {
    /// Garder la session déjà ouverte : une relance pendant la course.
    case keep
    /// En ouvrir une : le départ de la course, au premier plan, ou sa reprise au lancement de l'app.
    case create
    /// Fermer celle qui reste : le suivi ne doit plus continuer en arrière-plan (aperçu du départ).
    case end
    /// Ni session ni besoin d'en avoir une.
    case none

    public static func onStart(hasSession: Bool, keepsRunningInBackground: Bool) -> Self {
        switch (keepsRunningInBackground, hasSession) {
        case (true, true): .keep
        case (true, false): .create
        case (false, true): .end
        case (false, false): .none
        }
    }
}
