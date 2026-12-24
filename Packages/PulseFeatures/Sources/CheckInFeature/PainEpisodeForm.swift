import Foundation
import Observation
import PulseDomain

/// The state of the sheet for a pain during the year (#245): a new report (area and intensity), or the correction of an episode
/// (with its start and healing).
@MainActor
@Observable
public final class PainEpisodeForm {
    public var area: PainArea?
    public var intensity: PainIntensity?
    public var startedAt: Date
    public var isHealed: Bool
    public var healedAt: Date
    /// The save or delete failure, shown in the sheet, which stays open.
    public var errorMessage: String?
    /// True while saving: « Enregistrer » stays inactive.
    public var isSaving = false
    /// The corrected episode; `nil` for a new report.
    public let original: PainEpisode?

    /// A new report: neither area nor intensity chosen.
    public init(now: Date) {
        startedAt = now
        healedAt = now
        isHealed = false
        original = nil
    }

    /// The correction of `episode`.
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

    /// An area that cannot be used: the sheet advises consulting as soon as it is reported.
    public var advisesConsulting: Bool { intensity == .unusable && !isHealed }

    /// The corrected episode, with the sheet's values; `nil` for a new report or an incomplete sheet.
    public func corrected() -> PainEpisode? {
        guard var episode = original, let area, let intensity else { return nil }
        episode.area = area
        episode.intensity = intensity
        episode.startedAt = startedAt
        episode.healedAt = isHealed ? healedAt : nil
        return episode
    }
}
