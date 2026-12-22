import Foundation
import PulseDomain
import PulseServices

/// The training break covering today: the session card gives way to a calm card with « Reprendre aujourd'hui ».
struct PauseCardState: Equatable {
    var pause: TrainingBreak?
    /// The failure to end the break, shown under its card.
    var error: String?
    /// True while the break is being ended: the button stays inactive.
    var isEnding = false
}

extension TodayModel {
    var pause: TrainingBreak? { pauseCard.pause }
    /// True when the session card shows the break: a break covers today and no session was started or done today.
    var showsPause: Bool {
        guard pause != nil else { return false }
        switch card {
        case .loading, .done, .inProgress: return false
        case .strength, .mobilityOrRest, .run, .rest, .noProgram: return true
        }
    }

    /// True when the break can be ended from here: the Planning service is there to write it.
    var canEndPause: Bool { environment.planning != nil }

    /// Ends the break today, then reads the screen again: today's session comes back. Returns `true` when the plan changed, so
    /// the caller tells the rest of the app.
    @discardableResult
    func endPause() async -> Bool {
        guard let planning = environment.planning, let pause, !pauseCard.isEnding else { return false }
        pauseCard.isEnding = true
        defer { pauseCard.isEnding = false }
        pauseCard.error = nil
        do {
            try await planning.endBreak(pause.id)
        } catch {
            pauseCard.error = String(localized: "Pulse n'a pas pu arrêter ta pause.", bundle: .module)
            return false
        }
        pauseCard.pause = nil
        await refreshAfterCurrentRead()
        return true
    }
}
