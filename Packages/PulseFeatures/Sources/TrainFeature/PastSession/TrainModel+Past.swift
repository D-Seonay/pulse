import Foundation
import PulseServices

/// « Saisir une séance passée » (spec M4 §19.4): the form draft and the session it starts.
extension TrainModel {
    /// The app's time, which bounds the form date.
    var now: Date { environment.now() }

    func initialPastDraft() -> PastSessionDraft {
        PastSessionDraft.initial(now: environment.now(), calendar: environment.calendar)
    }

    /// What prevents entering the session, or `nil`.
    func pastProblem(_ draft: PastSessionDraft) -> String? {
        draft.problem(now: environment.now(), calendar: environment.calendar)
    }

    /// The routines the form offers: the strength days of the active program. A mixed day is left out: it is run with its
    /// stopwatch, and a session typed from its fallback stations would not be a mixed session.
    var pastRoutines: [RoutineSummary] {
        routines.filter { $0.day.kind == .strength && !$0.day.isMixed }
    }

    /// The session to enter: the chosen routine of the active program, as planned, or an empty session. `nil` until the session
    /// is finished.
    public func pastLaunch(_ draft: PastSessionDraft) -> SessionLaunch? {
        guard let interval = draft.interval(now: environment.now(), calendar: environment.calendar) else { return nil }
        let day = draft.routineID.flatMap { id in program?.days.first { $0.id == id && $0.kind == .strength && !$0.isMixed } }
        return SessionLaunch.past(day, programID: program?.id, interval: interval)
    }
}
