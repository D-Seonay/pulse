import Foundation

/// What Pulse says when its store did not open at launch (#216). The process then runs on an empty in-memory fallback store,
/// which only a relaunch replaces: the « stockage indisponible » screen says so in the foreground, but a background action
/// (« Pris » on a reminder, quick check-in answer, Siri shortcut) has no screen. It is refused, and the refusal is stated
/// here, rather than lost silently or written to a store nobody will read.
public enum StorageUnavailableText {
    /// A background write refused for lack of storage.
    public enum Refusal: Sendable, Equatable, CaseIterable {
        /// « Pris », on a supplement reminder.
        case supplementIntake
        /// A quick answer, on the check-in reminder.
        case checkIn
    }

    /// The reply of a Siri shortcut, whether it reads or writes: the fallback store is empty, any answer would be wrong.
    public static var shortcutReply: String {
        String(localized: "Pulse n'a pas pu ouvrir son stockage : rien n'a été lu ni enregistré. Ferme puis rouvre Pulse, puis recommence.",
               bundle: .module)
    }

    /// The title of the notification that replaces the reminder whose action was refused.
    public static func noticeTitle(_ refusal: Refusal) -> String {
        switch refusal {
        case .supplementIntake: String(localized: "Prise non enregistrée", bundle: .module)
        case .checkIn: String(localized: "Check-in non enregistré", bundle: .module)
        }
    }

    /// The body of that notification: what to do. Opening the app is not enough, the fallback store stays until the relaunch.
    public static var noticeBody: String {
        String(localized: "Pulse n'a pas pu ouvrir son stockage. Ferme puis rouvre Pulse, puis recommence.", bundle: .module)
    }
}
