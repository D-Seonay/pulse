import Foundation
import PulseDomain
import PulseServices

extension TodayModel {
    /// The deload of the profile and of the block of the active program, as Today reloaded them, at the present time (#247).
    var deloadStatus: DeloadStatus {
        Deload.status(profile: profile, block: program?.block, now: environment.now(), calendar: environment.calendar)
    }

    /// Accepts or declines the proposed deload week, then reloads Today: today's session follows the decision. A refused
    /// write keeps the proposal and the error, which the proposal card shows (today's score or check-in to do).
    public func decideDeload(_ accepted: Bool) async {
        // A second failure repeats the same message: clearing it first makes VoiceOver announce it again.
        deloadErrorMessage = nil
        do {
            try await environment.refresher.decideDeload(accepted)
        } catch {
            deloadErrorMessage = String(localized: "Pulse n'a pas pu enregistrer ta décision.", bundle: .module)
            return
        }
        await refresh()
    }
}
