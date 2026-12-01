import Foundation
import PulseDomain
import PulseServices

/// Les mots de la question posée sur la carte « Séance du jour » : le lendemain d'une séance manquée.
struct CatchUpPromptContent: Equatable {
    var message: String
    var acceptButton: String
    var keepButton: String
}

extension TodayModel {
    /// La question de la carte : `nil` sans offre, offre écartée, ou tant que la carte n'a pas de séance à remplacer.
    var catchUpPrompt: CatchUpPromptContent? {
        guard let offer = catchUpOffer else { return nil }
        switch card {
        case .loading, .noProgram, .done, .inProgress: return nil
        case .strength, .mobilityOrRest, .run, .rest: break
        }
        let missed = Self.name(of: offer.missed)
        let keep = offer.replaces.map { String(localized: "Garder \(Self.name(of: $0))", bundle: .module) }
            ?? String(localized: "Garder le repos", bundle: .module)
        return CatchUpPromptContent(
            message: String(localized: "Séance d'hier manquée : \(missed).", bundle: .module),
            acceptButton: String(localized: "Faire \(missed)", bundle: .module), keepButton: keep)
    }

    /// Lit l'offre du jour ; une lecture qui échoue, ou une offre déjà écartée, ne pose pas la question.
    func refreshCatchUpOffer() async {
        let offer = try? await environment.planning?.catchUpOffer()
        if let offer, environment.catchUpDismissals.isDismissed(offer.missedDate) {
            catchUpOffer = nil
        } else {
            catchUpOffer = offer
        }
    }

    /// Rattrape la séance d'hier aujourd'hui, puis relit l'accueil : la carte montre la séance rattrapée. Une erreur garde la
    /// question et s'affiche dessous.
    func acceptCatchUp() async {
        guard let planning = environment.planning, let offer = catchUpOffer else { return }
        // Un second échec redit le même message : l'effacer d'abord le fait annoncer de nouveau à VoiceOver.
        catchUpError = nil
        do {
            try await planning.catchUp(offer.missedDate, on: offer.today)
        } catch {
            catchUpError = String(localized: "Pulse n'a pas pu rattraper la séance d'hier.", bundle: .module)
            return
        }
        catchUpOffer = nil
        await refresh()
    }

    /// Garde la séance prévue : la question ne revient plus pour ce jour manqué.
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
