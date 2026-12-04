import Foundation

/// Un point GPS d'une course, tel que livré par le système.
public struct RunTrackPoint: Sendable, Equatable, Codable {
    public var timestamp: Date
    public var latitude: Double
    public var longitude: Double
    /// En mètres ; `nil` si le système n'en donne pas.
    public var altitude: Double?
    /// Rayon d'incertitude de la position, en mètres.
    public var horizontalAccuracy: Double
    public var verticalAccuracy: Double?

    public init(timestamp: Date, latitude: Double, longitude: Double, altitude: Double? = nil,
                horizontalAccuracy: Double, verticalAccuracy: Double? = nil) {
        self.timestamp = timestamp
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.horizontalAccuracy = horizontalAccuracy
        self.verticalAccuracy = verticalAccuracy
    }
}

/// Une pause de la course : le temps écoulé entre `start` et `end` ne compte pas en mouvement.
public struct RunPause: Sendable, Equatable, Codable {
    public var start: Date
    /// `nil` tant que la pause est en cours.
    public var end: Date?

    public init(start: Date, end: Date? = nil) {
        self.start = start
        self.end = end
    }
}

/// Le temps d'un kilomètre ; le dernier, partiel, couvre moins de 1 000 m.
public struct RunSplit: Sendable, Equatable, Codable {
    /// Rang du kilomètre, à partir de 1.
    public var kilometer: Int
    public var seconds: Double
    public var distanceMeters: Double

    public init(kilometer: Int, seconds: Double, distanceMeters: Double) {
        self.kilometer = kilometer
        self.seconds = seconds
        self.distanceMeters = distanceMeters
    }
}

/// Le tracé d'une course terminée, rattaché à sa séance (`id` est l'identifiant de la séance).
public struct RunTrack: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    /// Points simplifiés (environ 5 m) ; les points bruts ne sont pas gardés.
    public var points: [RunTrackPoint]
    public var splits: [RunSplit]
    public var elevationGainMeters: Double?
    /// Les efforts d'un fractionné guidé, dans l'ordre, pour leur allure ; vide pour une course libre.
    public var intervalEfforts: [RunIntervalEffort]
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID, points: [RunTrackPoint], splits: [RunSplit], elevationGainMeters: Double? = nil,
                intervalEfforts: [RunIntervalEffort] = [], createdAt: Date, updatedAt: Date) {
        self.id = id
        self.points = points
        self.splits = splits
        self.elevationGainMeters = elevationGainMeters
        self.intervalEfforts = intervalEfforts
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, points, splits, elevationGainMeters, intervalEfforts, createdAt, updatedAt
    }

    /// Un tracé écrit avant le fractionné guidé se relit sans efforts.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        points = try container.decode([RunTrackPoint].self, forKey: .points)
        splits = try container.decode([RunSplit].self, forKey: .splits)
        elevationGainMeters = try container.decodeIfPresent(Double.self, forKey: .elevationGainMeters)
        intervalEfforts = try container.decodeIfPresent([RunIntervalEffort].self, forKey: .intervalEfforts) ?? []
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}
