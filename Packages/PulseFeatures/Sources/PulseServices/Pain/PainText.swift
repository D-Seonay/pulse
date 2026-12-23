import Foundation
import PulseDomain

/// The texts for pains during the year (#245), shared by the home screen, « Pourquoi », the check-in and the Profile. Pulse
/// does not diagnose: the sentences say what changes and when to consult, never what the pain is.
public enum PainText {
    /// « Si la douleur dure ou t'empêche de bouger… »: the advice to consult.
    public static var consultAdvice: String {
        String(localized: """
            Ça dure ou ça te bloque : montre-le à un médecin ou à un kiné. Pulse adapte tes séances mais ne pose pas de diagnostic.
            """, bundle: .module)
    }

    /// The « Pourquoi » line: « Développé couché remplacé par Développé couché aux haltères : épaule douloureuse ».
    public static func change(_ change: PainChange, directory: ExerciseDirectory) -> String {
        let name = directory.info(change.exercise)?.name ?? String(localized: "Exercice inconnu", bundle: .module)
        let reason = change.area.soreName
        switch change.kind {
        case .replaced(let replacement):
            let other = directory.info(replacement)?.name ?? String(localized: "Exercice inconnu", bundle: .module)
            return String(localized: "\(name) remplacé par \(other) : \(reason)", bundle: .module)
        case .removed:
            return String(localized: "\(name) retiré : \(reason)", bundle: .module)
        }
    }

    /// « Depuis 4 jours », « Depuis aujourd'hui »: the duration of an active episode.
    public static func activeDuration(days: Int) -> String {
        days == 0 ? String(localized: "Depuis aujourd'hui", bundle: .module) : String(localized: "Depuis \(days) jours", bundle: .module)
    }

    /// « 6 jours »: the duration of a healed episode; « Moins d'un jour » on the same day.
    public static func pastDuration(days: Int) -> String {
        days == 0 ? String(localized: "Moins d'un jour", bundle: .module) : String(localized: "\(days) jours", bundle: .module)
    }
}

extension PainArea {
    /// « Épaules », « Lombaires », « Genoux », « Poignets »: the onboarding names.
    public var painName: String {
        switch self {
        case .shoulders: String(localized: "Épaules", bundle: .module)
        case .lowerBack: String(localized: "Lombaires", bundle: .module)
        case .knees: String(localized: "Genoux", bundle: .module)
        case .wrists: String(localized: "Poignets", bundle: .module)
        }
    }

    /// « Ton épaule, ça va mieux ? »: the morning follow-up question.
    public var followUpQuestion: String {
        switch self {
        case .shoulders: String(localized: "Ton épaule, ça va mieux ?", bundle: .module)
        case .lowerBack: String(localized: "Ton bas du dos, ça va mieux ?", bundle: .module)
        case .knees: String(localized: "Ton genou, ça va mieux ?", bundle: .module)
        case .wrists: String(localized: "Ton poignet, ça va mieux ?", bundle: .module)
        }
    }

    /// « épaule douloureuse »: the reason an exercise is replaced or removed.
    public var soreName: String {
        switch self {
        case .shoulders: String(localized: "épaule douloureuse", bundle: .module)
        case .lowerBack: String(localized: "bas du dos douloureux", bundle: .module)
        case .knees: String(localized: "genou douloureux", bundle: .module)
        case .wrists: String(localized: "poignet douloureux", bundle: .module)
        }
    }
}

extension PainIntensity {
    /// « Gêne », « Douleur », « Je ne peux pas l'utiliser ».
    public var label: String {
        switch self {
        case .discomfort: String(localized: "Gêne", bundle: .module)
        case .pain: String(localized: "Douleur", bundle: .module)
        case .unusable: String(localized: "Je ne peux pas l'utiliser", bundle: .module)
        }
    }
}

extension PainFollowUpAnswer {
    /// « Guéri », « Un peu mieux », « Pareil ou pire »: the answer to « Ton genou, ça va mieux ? ». « Guéri » agrees with the area of
    /// the question: « Guérie » for the shoulder.
    public func label(for area: PainArea) -> String {
        switch self {
        case .healed where area == .shoulders: String(localized: "Guérie", bundle: .module)
        case .healed: String(localized: "Guéri", bundle: .module)
        case .better: String(localized: "Un peu mieux", bundle: .module)
        case .same: String(localized: "Pareil ou pire", bundle: .module)
        }
    }
}
