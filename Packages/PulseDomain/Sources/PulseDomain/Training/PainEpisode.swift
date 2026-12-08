import Foundation

/// Ce que l'utilisateur dit de sa douleur quand il la signale (#245) : une gêne, une douleur, ou une zone qu'il ne peut pas
/// utiliser. Pulse ne pose pas de diagnostic : l'intensité règle seulement le conseil de consulter.
public enum PainIntensity: String, Sendable, Codable, CaseIterable {
    case discomfort
    case pain
    case unusable
}

/// Une douleur apparue en cours d'année (#245), datée et synchronisée : la zone, l'intensité, le jour où elle a été signalée,
/// la dernière fois que Pulse a demandé des nouvelles, et le jour de la guérison. Les douleurs du profil (`UserProfile.painAreas`)
/// restent les contraintes permanentes ; un épisode actif s'y ajoute le temps qu'il dure.
public struct PainEpisode: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var area: PainArea
    public var intensity: PainIntensity
    /// Le moment où la douleur a été signalée (ou corrigée à la main) : la durée et le rythme des questions partent de lui.
    public var startedAt: Date
    /// La dernière réponse à « ça va mieux ? » ; nulle tant que Pulse n'a rien demandé.
    public var lastAskedAt: Date?
    /// Le jour de la guérison ; nul tant que l'épisode est actif.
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

    /// Vrai tant que la douleur n'est pas guérie.
    public var isActive: Bool { healedAt == nil }
}
