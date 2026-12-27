import Foundation
import PulseServices

/// The texts of a program shared as a link (design of 2026-12-26, §6).
extension TrainText {
    /// « Mon programme « Haut / Bas » sur Pulse »: what goes with the link in a message.
    static func shareMessage(programName: String) -> String {
        String(localized: "Mon programme « \(programName) » sur Pulse", bundle: .module)
    }

    /// Under the share row: what the link holds and who can read it, or why this program has no link.
    static func shareNote(_ link: Result<URL, ProgramShareIssue>) -> String {
        switch link {
        case .success:
            String(localized: """
                Le lien contient ton programme : jours, exercices, séries et repos. Toute personne qui a le lien peut le lire.
                """, bundle: .module)
        case .failure(.noDay):
            String(localized: "Ajoute une routine ou une course pour partager ce programme.", bundle: .module)
        case .failure(.tooLarge):
            String(localized: """
                Ce programme est trop grand pour tenir dans un lien. Retire des routines ou des exercices pour le partager.
                """, bundle: .module)
        }
    }
}
