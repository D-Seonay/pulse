import Foundation

/// Ce que Pulse dit quand son magasin ne s'est pas ouvert au lancement (#216). Le processus tourne alors sur un magasin de
/// secours en mémoire, vide, que seule une relance remplace : l'écran « stockage indisponible » le dit au premier plan, mais
/// une action d'arrière-plan (« Pris » d'un rappel, réponse rapide au check-in, raccourci Siri) n'a pas d'écran. Elle est
/// refusée, et le refus est dit ici, plutôt que perdue en silence ou écrite dans un magasin que personne ne relira.
public enum StorageUnavailableText {
    /// Une écriture d'arrière-plan refusée faute de stockage.
    public enum Refusal: Sendable, Equatable, CaseIterable {
        /// « Pris », sur un rappel de complément.
        case supplementIntake
        /// Une réponse rapide, sur le rappel de check-in.
        case checkIn
    }

    /// La réponse d'un raccourci Siri, qu'il lise ou qu'il écrive : le magasin de secours est vide, toute réponse serait fausse.
    public static var shortcutReply: String {
        String(localized: "Pulse n'a pas pu ouvrir son stockage : rien n'a été lu ni enregistré. Ferme puis rouvre Pulse, puis recommence.",
               bundle: .module)
    }

    /// Le titre de la notification qui remplace le rappel dont l'action a été refusée.
    public static func noticeTitle(_ refusal: Refusal) -> String {
        switch refusal {
        case .supplementIntake: String(localized: "Prise non enregistrée", bundle: .module)
        case .checkIn: String(localized: "Check-in non enregistré", bundle: .module)
        }
    }

    /// Le corps de cette notification : quoi faire. Ouvrir l'app ne suffit pas, le magasin de secours reste en place jusqu'à
    /// la relance.
    public static var noticeBody: String {
        String(localized: "Pulse n'a pas pu ouvrir son stockage. Ferme puis rouvre Pulse, puis recommence.", bundle: .module)
    }
}
