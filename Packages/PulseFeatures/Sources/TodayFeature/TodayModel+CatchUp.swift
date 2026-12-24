import Foundation
import PulseDomain
import PulseServices

/// The words of the question asked on the « Séance du jour » card: the day after a missed session.
struct CatchUpPromptContent: Equatable {
    var message: String
    var acceptButton: String
    var keepButton: String
    /// What VoiceOver says for « Faire »: a rest day has no session to replace.
    var acceptHint: String
}

extension TodayModel {
    /// The question of the card: `nil` without an offer, with a dismissed offer, or while the card has no session to replace.
    var catchUpPrompt: CatchUpPromptContent? {
        guard let offer = catchUpOffer else { return nil }
        switch card {
        case .loading, .noProgram, .done, .inProgress: return nil
        case .strength, .mobilityOrRest, .run, .rest: break
        }
        let missed = Self.name(of: offer.missed)
        let keep = offer.replaces.map { String(localized: "Garder \(Self.name(of: $0))", bundle: .module) }
            ?? String(localized: "Garder le repos", bundle: .module)
        let hint = offer.replaces == nil
            ? String(localized: "Place la séance d'hier aujourd'hui ; elle passe rattrapée dans le Planning", bundle: .module)
            : String(localized: "Remplace la séance du jour ; celle d'hier passe rattrapée dans le Planning", bundle: .module)
        return CatchUpPromptContent(
            message: String(localized: "Séance d'hier manquée : \(missed).", bundle: .module),
            acceptButton: String(localized: "Faire \(missed)", bundle: .module), keepButton: keep, acceptHint: hint)
    }

    /// Reads today's offer; a read that fails, or an already dismissed offer, does not ask the question.
    func refreshCatchUpOffer() async {
        let offer = try? await environment.planning?.catchUpOffer()
        let shown = offer.flatMap { environment.catchUpDismissals.isDismissed($0.missedDate) ? nil : $0 }
        // An error does not outlive its offer: it is not shown under the question of another day.
        if shown != catchUpOffer { catchUpError = nil }
        catchUpOffer = shown
    }

    /// Catches up yesterday's session today, then reloads Today: the card shows the caught-up session. An error keeps the
    /// question and shows below it. Returns `true` when the plan changed: the caller tells the rest of the app.
    @discardableResult
    func acceptCatchUp() async -> Bool {
        guard let planning = environment.planning, let offer = catchUpOffer, !isCatchingUp else { return false }
        isCatchingUp = true
        defer { isCatchingUp = false }
        // A second failure repeats the same message: clearing it first makes VoiceOver announce it again.
        catchUpError = nil
        do {
            try await planning.catchUp(offer.missedDate, on: offer.today)
        } catch {
            catchUpError = String(localized: "Pulse n'a pas pu rattraper la séance d'hier.", bundle: .module)
            return false
        }
        catchUpOffer = nil
        // A read in progress would return without reading anything, on the previous session: we wait for it, then read again.
        await refreshAfterCurrentRead()
        return true
    }

    /// Keeps the planned session: the question does not come back for this missed day.
    func keepPlannedSession() {
        guard let offer = catchUpOffer else { return }
        environment.catchUpDismissals.dismiss(offer.missedDate)
        catchUpOffer = nil
        catchUpError = nil
    }

    private static func name(of day: RoutineDay) -> String {
        day.runType?.localizedName ?? day.name
    }
}
