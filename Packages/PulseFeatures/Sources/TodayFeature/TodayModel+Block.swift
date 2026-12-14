import Foundation
import PulseDomain
import PulseServices

/// La carte de fin de bloc de l'accueil (#247) : le bilan du bloc fini, « Relancer un bloc » et « Plus tard ».
struct TodayBlockEndState: Equatable {
    /// Le bilan à montrer ; `nil` sans bloc fini récent, une fois écarté ou relancé.
    var review: BlockReview?
    /// L'échec de la relance, montré sur la carte.
    var error: String?
    /// Vrai pendant la relance : les deux boutons restent inactifs.
    var isRelaunching = false
}

extension TodayModel {
    var blockReview: BlockReview? { blockEnd.review }

    /// Relit le bilan du bloc fini du programme actif. Des séances illisibles laissent la carte telle qu'elle était.
    func refreshBlockReview(now: Date) async {
        guard let window = BlockReviewer.window(program: program, now: now, calendar: environment.calendar) else {
            blockEnd.review = nil
            return
        }
        guard let sessions = try? await environment.workouts.sessions(from: window.start, to: window.end) else { return }
        let review = BlockReviewer.review(program: program, sessions: sessions, now: now, calendar: environment.calendar)
        blockEnd.review = review.flatMap { environment.blockReviewDismissals.isDismissed($0.dismissalKey) ? nil : $0 }
    }

    /// « Relancer un bloc » : la même durée, à partir du lundi suivant, puis l'accueil se relit. Un échec garde la carte et le dit.
    func relaunchBlock() async {
        guard let review = blockEnd.review, !blockEnd.isRelaunching else { return }
        blockEnd.isRelaunching = true
        defer { blockEnd.isRelaunching = false }
        // Un second échec redit le même message : l'effacer d'abord le fait annoncer de nouveau à VoiceOver.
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

    /// « Plus tard » : la carte de ce bloc ne revient plus ; le bloc se relance depuis l'éditeur de programme.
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
