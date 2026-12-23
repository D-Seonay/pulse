import AppIntents
import Foundation
import PulseDomain

/// « Démarrer la séance du jour »: opens Pulse on the `start-session` link, like the « Séance du jour » control; Today starts
/// the adapted session of the day, or reopens the one in progress. On a day with no strength session to start, Today stays shown.
struct StartTodaySessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Démarrer la séance du jour"
    static let description = IntentDescription("Ouvre Pulse et lance la séance du jour, ajustée à ta récupération.")

    func perform() async throws -> some IntentResult & OpensIntent {
        try .result(opensIntent: OpenURLIntent(AppLink.startSession.requiredURL))
    }
}

/// « Lancer une course »: opens Pulse on the start of today's run, or of a free run (`run` link).
struct StartRunIntent: AppIntent {
    static let title: LocalizedStringResource = "Lancer une course"
    static let description = IntentDescription("Ouvre Pulse sur le départ de la course du jour, ou d'une course libre.")

    func perform() async throws -> some IntentResult & OpensIntent {
        try .result(opensIntent: OpenURLIntent(AppLink.run.requiredURL))
    }
}

/// « Voir pourquoi », under the score read by Siri: opens Pulse on the « Pourquoi » screen of today's score (`why` link). With no
/// score to explain, Today is shown.
struct OpenWhyIntent: AppIntent {
    static let title: LocalizedStringResource = "Voir pourquoi"
    static let description = IntentDescription("Ouvre Pulse sur l'explication du score de récupération du jour.")
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult & OpensIntent {
        try .result(opensIntent: OpenURLIntent(AppLink.why.requiredURL))
    }
}

extension AppLink {
    /// The link URL; an error rather than an empty link if it cannot be built.
    var requiredURL: URL {
        get throws {
            guard let url else { throw URLError(.badURL) }
            return url
        }
    }
}
