import Foundation
import PulseDomain
import SwiftData

/// A pain reported during the year (V17, #245), synced. Area and intensity kept as raw text: an unknown area,
/// written by a newer version, makes the episode ignored on read rather than attached to another area; an
/// unknown intensity reads as « douleur ». All fields are optional or have a default value, with no uniqueness
/// constraint (CloudKit).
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

    /// The episode, or `nil` for an area this version does not know.
    public func toDomain() -> PainEpisode? {
        guard let area = PainArea(rawValue: area) else { return nil }
        return PainEpisode(id: id, area: area, intensity: .stored(intensity, default: .pain), startedAt: startedAt,
                           lastAskedAt: lastAskedAt, healedAt: healedAt, createdAt: createdAt, updatedAt: updatedAt)
    }
}
