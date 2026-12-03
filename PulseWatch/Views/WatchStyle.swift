import PulseWatchLink
import SwiftUI

/// Les styles de la montre (spec V2c §4.3 et §7) : fond noir pur, texte blanc, la couleur d'accent des ressources de la montre et
/// les styles du système. Le design system de l'iPhone n'est pas porté sur watchOS.
enum WatchStyle {
    /// Texte secondaire : gris clair, contraste supérieur à 12:1 sur le noir (le gris `.secondary` du système est plus sombre).
    static let secondary = Color(white: 0.8)
    /// Fond d'un bouton grisé.
    static let disabledFill = Color(white: 0.2)
}

/// Les identifiants des tests d'interface. `PulseWatchUITests/WatchSessionUITests.swift` les recopie : la cible de tests ne voit
/// pas le code de l'app, une valeur changée ici doit l'être là-bas.
enum WatchAccessibilityID {
    static let idle = "watch.idle"
    static let healthPermission = "watch.health"
    static let setHeader = "watch.set.header"
    static let validate = "watch.set.validate"
    static let restTimer = "watch.rest.timer"
    static let skip = "watch.rest.skip"
    static let allDone = "watch.allDone"
    static let ended = "watch.ended"
    static let waitingOnPhone = "watch.waitingOnPhone"

    static func field(_ field: WatchValueField) -> String {
        switch field {
        case .weight: "watch.set.weight"
        case .reps: "watch.set.reps"
        case .duration: "watch.set.duration"
        }
    }
}

/// Le bouton principal (« Valider », « Continuer ») : pleine largeur, texte noir sur la couleur d'accent, gris quand il est désactivé.
/// Le texte passe à la ligne aux grandes tailles, jamais tronqué.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.vertical, 4)
            .foregroundStyle(isEnabled ? Color.black : WatchStyle.secondary)
            .background(isEnabled ? Color.accentColor : WatchStyle.disabledFill, in: .rect(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
