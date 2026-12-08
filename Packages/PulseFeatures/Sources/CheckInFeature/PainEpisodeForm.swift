import Foundation
import Observation
import PulseDomain

/// L'état de la feuille d'une douleur en cours d'année (#245) : un nouveau signalement (zone et intensité), ou la correction d'un
/// épisode (avec son début et sa guérison).
@MainActor
@Observable
public final class PainEpisodeForm {
    public var area: PainArea?
    public var intensity: PainIntensity?
    public var startedAt: Date
    public var isHealed: Bool
    public var healedAt: Date
    /// L'échec de l'enregistrement ou de la suppression, montré dans la feuille, qui reste ouverte.
    public var errorMessage: String?
    /// Vrai pendant l'enregistrement : « Enregistrer » reste inactif.
    public var isSaving = false
    /// L'épisode corrigé ; `nil` pour un nouveau signalement.
    public let original: PainEpisode?

    /// Un nouveau signalement : ni zone ni intensité choisies.
    public init(now: Date) {
        startedAt = now
        healedAt = now
        isHealed = false
        original = nil
    }

    /// La correction de `episode`.
    public init(editing episode: PainEpisode, now: Date) {
        area = episode.area
        intensity = episode.intensity
        startedAt = episode.startedAt
        isHealed = episode.healedAt != nil
        healedAt = episode.healedAt ?? now
        original = episode
    }

    public var isEditing: Bool { original != nil }

    public var canSave: Bool { area != nil && intensity != nil && !isSaving }

    /// Une zone qu'on ne peut pas utiliser : la feuille conseille de consulter dès le signalement.
    public var advisesConsulting: Bool { intensity == .unusable && !isHealed }

    /// L'épisode corrigé, avec les valeurs de la feuille ; `nil` pour un nouveau signalement ou une feuille incomplète.
    public func corrected() -> PainEpisode? {
        guard var episode = original, let area, let intensity else { return nil }
        episode.area = area
        episode.intensity = intensity
        episode.startedAt = startedAt
        episode.healedAt = isHealed ? healedAt : nil
        return episode
    }
}
