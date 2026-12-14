import Foundation
import PulseDomain
import SwiftData

/// Une douleur signalée en cours d'année (V17, #245), synchronisée. Zone et intensité gardées en texte brut : une zone inconnue,
/// écrite par une version plus récente, fait ignorer l'épisode à la lecture plutôt que de le rattacher à une autre zone ; une
/// intensité inconnue se lit « douleur ». Tous les champs sont optionnels ou ont une valeur par défaut, sans contrainte
/// d'unicité (CloudKit).
@Model
public final class StoredPainEpisode {
    public var id: UUID = UUID()
    public var area: String = PainArea.shoulders.rawValue
    public var intensity: String = PainIntensity.pain.rawValue
    public var startedAt: Date = Date()
    public var lastAskedAt: Date?
    public var healedAt: Date?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ episode: PainEpisode) {
        id = episode.id
        createdAt = episode.createdAt
        apply(episode)
    }

    public func apply(_ episode: PainEpisode) {
        area = episode.area.rawValue
        intensity = episode.intensity.rawValue
        startedAt = episode.startedAt
        lastAskedAt = episode.lastAskedAt
        healedAt = episode.healedAt
        updatedAt = episode.updatedAt
    }

    /// L'épisode, ou `nil` pour une zone que cette version ne connaît pas.
    public func toDomain() -> PainEpisode? {
        guard let area = PainArea(rawValue: area) else { return nil }
        return PainEpisode(id: id, area: area, intensity: .stored(intensity, default: .pain), startedAt: startedAt,
                           lastAskedAt: lastAskedAt, healedAt: healedAt, createdAt: createdAt, updatedAt: updatedAt)
    }
}
