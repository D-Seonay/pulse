import Foundation

/// What the user says about their pain when they report it (#245): a discomfort, a pain, or an area they cannot use.
/// Pulse does not diagnose: the intensity only sets the advice to see a professional.
public enum PainIntensity: String, Sendable, Codable, CaseIterable {
    case discomfort
    case pain
    case unusable
}

/// A pain that appeared during the year (#245), dated and synced: the area, the intensity, the day it was reported, the
/// last time Pulse asked for news, and the day it healed. The profile pains (`UserProfile.painAreas`) stay the permanent
/// constraints; an active episode is added to them for as long as it lasts.
public struct PainEpisode: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var area: PainArea
    public var intensity: PainIntensity
    /// When the pain was reported (or corrected by hand): its duration and the pace of the questions start from it.
    public var startedAt: Date
    /// The last answer to « ça va mieux ? »; nil until Pulse has asked.
    public var lastAskedAt: Date?
    /// The day it healed; nil while the episode is active.
    public var healedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), area: PainArea, intensity: PainIntensity, startedAt: Date, lastAskedAt: Date? = nil,
                healedAt: Date? = nil, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.area = area
        self.intensity = intensity
        self.startedAt = startedAt
        self.lastAskedAt = lastAskedAt
        self.healedAt = healedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// True while the pain has not healed.
    public var isActive: Bool { healedAt == nil }
}
