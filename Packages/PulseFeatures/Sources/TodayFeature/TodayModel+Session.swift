import Foundation
import PulseDomain
import PulseServices

/// A sheet opened from the « Séance du jour » card.
public enum TodaySheet: Identifiable, Equatable {
    case mobility
    /// « J'ai une douleur » (#245).
    case painReport

    public var id: String {
        switch self {
        case .mobility: "mobility"
        case .painReport: "painReport"
        }
    }
}

extension TodayModel {
    /// What « Démarrer la séance » starts: the adjusted day, or the planned day when `startsOriginal` (« Séance d'origine »,
    /// « Démarrer quand même ») with the category adjustments refused. `nil` outside a strength card to start
    /// (mobility or rest, run, rest, no program, session done or in progress).
    public func sessionLaunch(startsOriginal: Bool) -> SessionLaunch? {
        guard case .strength = card, let day = session?.originalDay else { return nil }
        return SessionLaunch.routine(day, programID: profile?.activeProgramID, recovery: scoredToday,
                                     originalChosen: startsOriginal, profile: profile, checkIn: todayCheckIn,
                                     deload: deloadStatus, block: session?.block)
    }

    /// The session as the card shows it: the original if it was restored, the adjusted one otherwise. The app also starts it from the
    /// « Séance du jour » control. While today's check-in is waiting, it is the planned session, without adjustment for lack of a score:
    /// what the Session tab also starts. The check-in stays offered, it is not a required step.
    public func shownSessionLaunch() -> SessionLaunch? {
        sessionLaunch(startsOriginal: session?.status == .restored)
    }

    /// True while today's check-in is waiting and the card shows a strength session to start: the card then offers
    /// « Démarrer sans check-in », which starts `shownSessionLaunch()`.
    var canStartWithoutCheckIn: Bool {
        guard case .needsCheckIn = score, case .strength = card else { return false }
        return true
    }

    /// The action docked at the bottom of Today, based on the card and the score (see `TodayPrimaryAction.make`).
    /// Nothing during a training break: the card shows the break and its « Reprendre aujourd'hui » instead.
    var primaryAction: TodayPrimaryAction? {
        guard !showsPause else { return nil }
        return TodayPrimaryAction.make(card: card, score: score)
    }

    /// Opens the 20 min of mobility. Nothing is saved.
    public func startMobility() {
        sheet = .mobility
    }
}
