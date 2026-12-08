import Foundation
import PulseDomain
import PulseRecoveryEngine

/// La réponse à « Ton épaule, ça va mieux ? » (#245).
public enum PainFollowUpAnswer: Sendable, Equatable, CaseIterable {
    case healed
    case better
    case same
}

/// Les règles des douleurs en cours d'année (#245). Pures : les épisodes et le profil sont lus avant l'appel. Pulse ne pose pas
/// de diagnostic : il retire ou remplace ce qui sollicite la zone, demande des nouvelles et conseille de consulter.
public enum PainRules {
    /// Une question tous les trois jours de calendrier, depuis le signalement ou la dernière réponse.
    public static let followUpIntervalDays = 3
    /// Au-delà de deux semaines sans guérison, Pulse conseille de consulter.
    public static let consultAfterDays = 14
    /// Une guérison de moins de quatre semaines rend la reprise allégée aux exercices écartés : au-delà, la reprise après une
    /// pause (`LoadDropRule.layoffDays`) prend le relais.
    public static let returnWindowDays = LoadDropRule.layoffDays - 1

    /// Les zones des épisodes actifs.
    public static func activeAreas(_ episodes: [PainEpisode]) -> Set<PainArea> {
        Set(episodes.filter(\.isActive).map(\.area))
    }

    /// Les zones à ménager : les douleurs permanentes du profil et celles des épisodes actifs.
    public static func effectiveAreas(profile: UserProfile?, episodes: [PainEpisode]) -> Set<PainArea> {
        Set(profile?.painAreas ?? []).union(activeAreas(episodes))
    }

    /// Les jours de calendrier de l'épisode : du début à la guérison, ou à `now` tant qu'il dure.
    public static func days(of episode: PainEpisode, now: Date, calendar: Calendar) -> Int {
        max(0, LoadDropRule.calendarDays(from: episode.startedAt, to: episode.healedAt ?? now, calendar: calendar))
    }

    /// L'épisode actif dont Pulse doit demander des nouvelles aujourd'hui : trois jours de calendrier au moins depuis le
    /// signalement ou la dernière réponse. Le plus ancien d'abord ; `nil` sans question à poser.
    public static func followUpDue(_ episodes: [PainEpisode], now: Date, calendar: Calendar) -> PainEpisode? {
        episodes.filter(\.isActive)
            .filter { LoadDropRule.calendarDays(from: $0.lastAskedAt ?? $0.startedAt, to: now, calendar: calendar) >= followUpIntervalDays }
            .min { $0.startedAt < $1.startedAt }
    }

    /// Vrai quand Pulse conseille de consulter : une zone qu'on ne peut pas utiliser, ou une douleur qui dure depuis deux
    /// semaines sans guérir.
    public static func advisesConsulting(_ episode: PainEpisode, now: Date, calendar: Calendar) -> Bool {
        episode.isActive && (episode.intensity == .unusable || days(of: episode, now: now, calendar: calendar) >= consultAfterDays)
    }

    /// L'épisode après la réponse à la question du jour : « Guéri » le ferme, les deux autres notent seulement la question ;
    /// la question suivante vient trois jours plus tard.
    public static func answering(_ episode: PainEpisode, with answer: PainFollowUpAnswer, now: Date) -> PainEpisode {
        var answered = episode
        answered.lastAskedAt = now
        answered.updatedAt = now
        if answer == .healed { answered.healedAt = now }
        return answered
    }

    /// La zone guérie depuis moins de `returnWindowDays` jours qui vaut une reprise allégée à un exercice qui la sollicite
    /// (`riskAreas`), s'il n'a pas été refait depuis la guérison (`lastDoneAt`). `nil` sans reprise : aucune guérison récente,
    /// l'exercice déjà refait, ou la zone de nouveau douloureuse (l'exercice est alors écarté).
    public static func returningArea(riskAreas: [PainArea], episodes: [PainEpisode], lastDoneAt: Date?, now: Date,
                                     calendar: Calendar) -> PainArea? {
        let active = activeAreas(episodes)
        let healed = episodes.compactMap { episode -> (area: PainArea, healedAt: Date)? in
            guard let healedAt = episode.healedAt, riskAreas.contains(episode.area), !active.contains(episode.area),
                  healedAt <= now,
                  LoadDropRule.calendarDays(from: healedAt, to: now, calendar: calendar) <= returnWindowDays else { return nil }
            return (episode.area, healedAt)
        }
        return healed.filter { entry in lastDoneAt.map { $0 < entry.healedAt } ?? true }.max { $0.healedAt < $1.healedAt }?.area
    }
}
