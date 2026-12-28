import Foundation
import PulseServices

/// The texts of a program shared as a link, on the sender's side then on the receiver's (design of 2026-12-26, §6 and §7).
extension TrainText {
    // MARK: - Sending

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

    // MARK: - Receiving

    /// « 4 séances par semaine »: the training days of the week of a received program.
    static func sessionsPerWeek(_ count: Int) -> String {
        String(localized: "\(sessions(count)) par semaine", bundle: .module)
    }

    /// After « Ajouter sans l'activer »: where the program went.
    static var receivedProgramAdded: String {
        String(localized: "Programme ajouté. Tu le retrouves dans Séance › Mon programme.", bundle: .module)
    }

    /// A save that failed: nothing visible changed.
    static var receivedProgramNotAdded: String {
        String(localized: "Pulse n'a pas pu ajouter ce programme.", bundle: .module)
    }

    /// A link written by a later version of Pulse.
    static var linkFromNewerVersion: String {
        String(localized: "Ce lien a été créé avec une version plus récente de Pulse. Mets l'app à jour pour l'ouvrir.",
               bundle: .module)
    }

    /// A link that is not a program: cut, damaged or over a limit.
    static var linkUnreadable: String {
        String(localized: "Ce lien de programme est incomplet ou abîmé. Demande à la personne de te le renvoyer.", bundle: .module)
    }

    /// What the sheet says before its buttons, in this order: the exercises of the sender a save adds to the user's, then
    /// the exercises and the runs of the link that this version leaves out. Nothing for a count of 0.
    static func receivedNotices(createdExercises: Int, droppedExercises: Int, droppedRuns: Int) -> [String] {
        [createdExercisesNotice(createdExercises), droppedExercisesNotice(droppedExercises), droppedRunsNotice(droppedRuns)]
            .compactMap { $0 }
    }

    private static func createdExercisesNotice(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return count == 1
            ? String(localized: "1 exercice créé par l'expéditeur sera ajouté à tes exercices.", bundle: .module)
            : String(localized: "\(count) exercices créés par l'expéditeur seront ajoutés à tes exercices.", bundle: .module)
    }

    private static func droppedExercisesNotice(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return count == 1
            ? String(localized: "1 exercice inconnu de cette version n'est pas repris. Mets Pulse à jour pour l'avoir.",
                     bundle: .module)
            : String(localized: "\(count) exercices inconnus de cette version ne sont pas repris. Mets Pulse à jour pour les avoir.",
                     bundle: .module)
    }

    private static func droppedRunsNotice(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return count == 1
            ? String(localized: "1 course d'un type inconnu de cette version n'est pas reprise. Mets Pulse à jour pour l'avoir.",
                     bundle: .module)
            : String(localized: """
                \(count) courses d'un type inconnu de cette version ne sont pas reprises. Mets Pulse à jour pour les avoir.
                """, bundle: .module)
    }
}
