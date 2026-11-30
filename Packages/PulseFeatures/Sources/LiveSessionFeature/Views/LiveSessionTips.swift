#if os(iOS)
import ActivityKit
#endif
import PulseServices
import SwiftUI
import TipKit

/// Les astuces de la séance en direct (issue #100) : le balayage d'une série, puis la validation depuis la Live Activity.
public enum LiveSessionTips {
    /// Une séance enregistrée depuis le récap : l'astuce de la Live Activity attend la séance suivante.
    public static let sessionFinished = Tips.Event(id: "pulse.session.finished")

    /// Les astuces que « Revoir les astuces » remet en jeu.
    public static var all: [any Tip] { [SwipeSetTip(), LiveActivityTip()] }
}

/// Quand les astuces de la séance deviennent éligibles. TipKit ne fait que les montrer une fois.
enum LiveSessionTipRules {
    /// Le balayage, à la deuxième série : une série déjà validée, une autre encore à faire. À la première séance, c'est la
    /// deuxième série de la première séance.
    static func swipeSet(in session: LiveSession) -> Bool {
        let sets = session.exercises.flatMap(\.sets)
        return sets.contains { $0.completedAt != nil } && sets.contains { $0.completedAt == nil }
    }

    /// « Valider » sur la Live Activity : pendant une vraie séance (pas une saisie après coup, qui n'a pas d'activité), Live
    /// Activities permises, dès qu'une série est validée et qu'une autre reste à faire.
    static func liveActivity(in session: LiveSession, activitiesEnabled: Bool) -> Bool {
        activitiesEnabled && !session.isPastEntry && swipeSet(in: session)
    }

    /// Vrai quand l'iPhone permet les Live Activities à Pulse.
    static var activitiesEnabled: Bool {
        #if os(iOS)
        ActivityAuthorizationInfo().areActivitiesEnabled
        #else
        false
        #endif
    }
}

/// Balayer une série vers la droite la valide, vers la gauche la supprime. Montrée une fois, même à la première séance.
struct SwipeSetTip: Tip {
    /// Tenu par l'écran de la séance d'après `LiveSessionTipRules.swipeSet` ; en mémoire seulement, relu à chaque ouverture.
    @Parameter(.transient) static var isEligible: Bool = false

    var id: String { "pulse.tip.swipeSet" }

    var title: Text {
        Text(String(localized: "Balaie une série", bundle: .module))
    }

    var message: Text? {
        Text(String(localized: "Vers la droite pour la valider, vers la gauche pour la supprimer.", bundle: .module))
    }

    var image: Image? { Image(systemName: "hand.draw") }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 }
    }

    /// Le moment compte plus que le rythme d'une astuce par jour : le balayage se montre à la deuxième série, quoi qu'il arrive.
    var options: [any TipOption] {
        Tips.IgnoresDisplayFrequency(true)
        Tips.MaxDisplayCount(1)
    }
}

/// « Valider » sur la Live Activity coche la série suivante sans ouvrir Pulse. À partir de la deuxième séance enregistrée,
/// après l'astuce du balayage.
struct LiveActivityTip: Tip {
    /// Tenu par l'écran de la séance d'après `LiveSessionTipRules.liveActivity` ; en mémoire seulement.
    @Parameter(.transient) static var isEligible: Bool = false

    var id: String { "pulse.tip.liveActivity" }

    var title: Text {
        Text(String(localized: "Valide sans ouvrir Pulse", bundle: .module))
    }

    var message: Text? {
        Text(String(localized: "Sur l'écran verrouillé, « Valider » coche la série suivante et lance le repos.", bundle: .module))
    }

    var image: Image? { Image(systemName: "lock.iphone") }

    var rules: [Rule] {
        #Rule(Self.$isEligible) { $0 }
        #Rule(LiveSessionTips.sessionFinished) { $0.donations.count >= 1 }
    }

    var options: [any TipOption] {
        Tips.MaxDisplayCount(1)
    }
}
