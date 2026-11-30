#if os(iOS)
import ActivityKit
#endif
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TipKit

/// Les astuces de la séance en direct (issue #100) : le balayage d'une série, puis la validation depuis la Live Activity.
public enum LiveSessionTips {
    /// Un geste que montre une astuce de la séance.
    public enum Gesture: Sendable {
        /// Balayer une série, vers la droite ou vers la gauche.
        case swipeSet
        /// « Valider » sur la Live Activity.
        case validateFromActivity
    }

    /// Une vraie séance enregistrée : l'astuce de la Live Activity attend la séance suivante.
    static let sessionFinished = Tips.Event(id: "pulse.session.finished")

    /// Les astuces que « Revoir les astuces » remet en jeu.
    public static var all: [any Tip] { [SwipeSetTip(), LiveActivityTip()] }

    /// L'astuce qui explique `gesture`.
    static func tip(for gesture: Gesture) -> any Tip {
        switch gesture {
        case .swipeSet: SwipeSetTip()
        case .validateFromActivity: LiveActivityTip()
        }
    }

    /// Le geste vient d'être fait : son astuce ne se montre plus. L'app l'appelle aussi pour « Valider » sur la Live Activity,
    /// dont l'intention s'exécute dans son processus.
    @MainActor
    public static func performed(_ gesture: Gesture) {
        PulseTips.actionPerformed(tip(for: gesture))
    }

    /// La séance vient d'être écrite, terminée depuis le récap ou abandonnée avec ses séries : l'événement que l'astuce de la
    /// Live Activity attend. Appelée une fois par fin de séance, là où le service rend la séance écrite.
    @MainActor
    static func sessionSaved(_ saved: WorkoutSession, isPastEntry: Bool) {
        guard LiveSessionTipRules.countsAsSavedSession(setCount: saved.sets.count, isPastEntry: isPastEntry) else { return }
        PulseTips.donate(sessionFinished)
    }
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

    /// Une séance compte pour l'astuce de la Live Activity quand elle est écrite avec des séries pendant une vraie séance : une
    /// saisie après coup n'a pas de Live Activity, et un abandon sans série n'écrit rien.
    static func countsAsSavedSession(setCount: Int, isPastEntry: Bool) -> Bool {
        setCount > 0 && !isPastEntry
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
