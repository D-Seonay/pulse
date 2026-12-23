#if os(iOS)
import ActivityKit
#endif
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TipKit

/// The live session tips (issue #100): swiping a set, then validating from the Live Activity.
public enum LiveSessionTips {
    /// A gesture that a session tip shows.
    public enum Gesture: Sendable {
        /// Swipe a set, to the right or to the left.
        case swipeSet
        /// « Valider » on the Live Activity.
        case validateFromActivity
    }

    /// A real saved session: the Live Activity tip waits for the next session.
    static let sessionFinished = Tips.Event(id: "pulse.session.finished")

    /// The tips that « Revoir les astuces » puts back in play.
    public static var all: [any Tip] { [SwipeSetTip(), LiveActivityTip()] }

    /// The tip that explains `gesture`.
    static func tip(for gesture: Gesture) -> any Tip {
        switch gesture {
        case .swipeSet: SwipeSetTip()
        case .validateFromActivity: LiveActivityTip()
        }
    }

    /// The gesture was just done: its tip is no longer shown. The app also calls it for « Valider » on the Live Activity,
    /// whose intent runs in its own process.
    @MainActor
    public static func performed(_ gesture: Gesture) {
        PulseTips.actionPerformed(tip(for: gesture))
    }

    /// The session was just written, finished from the recap or abandoned with its sets: the event the Live Activity tip
    /// waits for. Called once per end of session, where the service returns the written session.
    @MainActor
    static func sessionSaved(_ saved: WorkoutSession, isPastEntry: Bool) {
        guard LiveSessionTipRules.countsAsSavedSession(setCount: saved.sets.count, isPastEntry: isPastEntry) else { return }
        PulseTips.donate(sessionFinished)
    }
}

/// When the session tips become eligible. TipKit only shows them once.
enum LiveSessionTipRules {
    /// The swipe, at the second set: one set already validated, another still to do. On the first session, it is the
    /// second set of the first session.
    static func swipeSet(in session: LiveSession) -> Bool {
        let sets = session.exercises.flatMap(\.sets)
        return sets.contains { $0.completedAt != nil } && sets.contains { $0.completedAt == nil }
    }

    /// « Valider » on the Live Activity: during a real session (not an after-the-fact entry, which has no activity), Live
    /// Activities allowed, as soon as one set is validated and another remains to do.
    static func liveActivity(in session: LiveSession, activitiesEnabled: Bool) -> Bool {
        activitiesEnabled && !session.isPastEntry && swipeSet(in: session)
    }

    /// A session counts for the Live Activity tip when it is written with sets during a real session: an after-the-fact
    /// entry has no Live Activity, and an abandon without sets writes nothing.
    static func countsAsSavedSession(setCount: Int, isPastEntry: Bool) -> Bool {
        setCount > 0 && !isPastEntry
    }

    /// True when the iPhone allows Live Activities for Pulse.
    static var activitiesEnabled: Bool {
        #if os(iOS)
        ActivityAuthorizationInfo().areActivitiesEnabled
        #else
        false
        #endif
    }
}

/// Swiping a set to the right validates it, to the left deletes it. Shown once, even on the first session.
struct SwipeSetTip: Tip {
    /// Held by the session screen from `LiveSessionTipRules.swipeSet`; in memory only, read again at each opening.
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

    /// The moment matters more than the rhythm of one tip a day: the swipe shows at the second set, whatever happens.
    var options: [any TipOption] {
        Tips.IgnoresDisplayFrequency(true)
        Tips.MaxDisplayCount(1)
    }
}

/// « Valider » on the Live Activity checks the next set without opening Pulse. From the second saved session on,
/// after the swipe tip.
struct LiveActivityTip: Tip {
    /// Held by the session screen from `LiveSessionTipRules.liveActivity`; in memory only.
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
