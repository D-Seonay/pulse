import Foundation
import PulseDomain
import PulseServices

/// The end-of-block card on Today (#247): the recap of the finished block, « Relancer un bloc » and « Plus tard ».
struct TodayBlockEndState: Equatable {
    /// The recap to show; `nil` without a recently finished block, once dismissed or relaunched.
    var review: BlockReview?
    /// The failure of the relaunch, shown on the card.
    var error: String?
    /// True during the relaunch: both buttons stay disabled.
    var isRelaunching = false
}

extension TodayModel {
    var blockReview: BlockReview? { blockEnd.review }

    /// Reloads the recap of the finished block of the active program. Unreadable sessions leave the card as it was.
    func refreshBlockReview(now: Date) async {
        guard let window = BlockReviewer.window(program: program, now: now, calendar: environment.calendar) else {
            blockEnd.review = nil
            return
        }
        guard let sessions = try? await environment.workouts.sessions(from: window.start, to: window.end) else { return }
        let review = BlockReviewer.review(program: program, sessions: sessions, now: now, calendar: environment.calendar)
        blockEnd.review = review.flatMap { environment.blockReviewDismissals.isDismissed($0.dismissalKey) ? nil : $0 }
    }

    /// « Relancer un bloc »: the same duration, starting the following Monday, then Today reloads. A failure keeps the card and says so.
    func relaunchBlock() async {
        guard let review = blockEnd.review, !blockEnd.isRelaunching else { return }
        blockEnd.isRelaunching = true
        defer { blockEnd.isRelaunching = false }
        // A second failure repeats the same message: clearing it first makes VoiceOver announce it again.
        blockEnd.error = nil
        do {
            try await environment.refresher.relaunchBlock(programID: review.programID)
        } catch {
            blockEnd.error = String(localized: "Pulse n'a pas pu relancer le bloc.", bundle: .module)
            return
        }
        blockEnd.review = nil
        environment.onDataChanged()
        await refresh()
    }

    /// « Plus tard »: the card of this block does not come back; the block is relaunched from the program editor.
    func postponeBlockReview() {
        guard let review = blockEnd.review else { return }
        environment.blockReviewDismissals.dismiss(review.dismissalKey)
        blockEnd = TodayBlockEndState()
    }

    /// « 6 semaines terminées : 14 séances faites, 3 records battus. »
    static func blockReviewMessage(_ review: BlockReview) -> String {
        let weeks = BlockText.duration(weeks: review.block.weeks)
        let sessions = switch review.sessionsDone {
        case 0: String(localized: "aucune séance faite", bundle: .module)
        case 1: String(localized: "1 séance faite", bundle: .module)
        default: String(localized: "\(review.sessionsDone) séances faites", bundle: .module)
        }
        switch review.records {
        case 0:
            return String(localized: "\(weeks) terminées : \(sessions), pas de nouveau record cette fois.", bundle: .module)
        case 1:
            return String(localized: "\(weeks) terminées : \(sessions), 1 record battu.", bundle: .module)
        default:
            return String(localized: "\(weeks) terminées : \(sessions), \(review.records) records battus.", bundle: .module)
        }
    }
}
