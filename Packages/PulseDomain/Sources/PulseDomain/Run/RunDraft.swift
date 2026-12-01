import Foundation

/// L'état d'une course en cours, écrit régulièrement pour la reprendre après une interruption.
public struct RunDraft: Sendable, Equatable, Codable {
    public var sessionID: UUID
    public var launch: RunLaunch
    public var startedAt: Date
    public var pauses: [RunPause]
    /// Points bruts, avant filtrage et simplification.
    public var points: [RunTrackPoint]
    /// Fréquences cardiaques livrées par la séance HealthKit ; elles restent locales (frontière M8).
    public var heartRates: [Double]
    /// Vrai si la localisation a été refusée : la course continue sans tracé.
    public var locationDenied: Bool
    /// L'entraînement déjà écrit dans Santé par une fin dont l'enregistrement a échoué : la reprise le réutilise au lieu d'en
    /// écrire un second. Absent des brouillons plus anciens.
    public var healthKitUUID: UUID?
    /// Vrai si HealthKit a gardé l'entraînement pour l'écrire au déverrouillage : il n'est jamais écrit une seconde fois.
    /// Faux pour les brouillons plus anciens.
    public var healthWriteDeferred: Bool
    /// Les gestes « Bloc suivant » du fractionné, chacun avec le bloc qu'il termine : le bloc en cours se recalcule ainsi après
    /// un crash. Vide pour les brouillons plus anciens.
    public var intervalSkips: [RunIntervalSkip]
    public var updatedAt: Date

    public init(sessionID: UUID, launch: RunLaunch, startedAt: Date, pauses: [RunPause] = [],
                points: [RunTrackPoint] = [], heartRates: [Double] = [], locationDenied: Bool = false,
                healthKitUUID: UUID? = nil, healthWriteDeferred: Bool = false, intervalSkips: [RunIntervalSkip] = [], updatedAt: Date) {
        self.sessionID = sessionID
        self.launch = launch
        self.startedAt = startedAt
        self.pauses = pauses
        self.points = points
        self.heartRates = heartRates
        self.locationDenied = locationDenied
        self.healthKitUUID = healthKitUUID
        self.healthWriteDeferred = healthWriteDeferred
        self.intervalSkips = intervalSkips
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case sessionID, launch, startedAt, pauses, points, heartRates, locationDenied, healthKitUUID, healthWriteDeferred, intervalSkips,
             updatedAt
    }

    /// Un brouillon écrit avant l'ajout de `healthWriteDeferred` ou de `intervalSkips` se relit sans eux ; des gestes écrits sans
    /// leur bloc se relisent sans bloc (voir `RunIntervalSkip`).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionID = try container.decode(UUID.self, forKey: .sessionID)
        launch = try container.decode(RunLaunch.self, forKey: .launch)
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        pauses = try container.decode([RunPause].self, forKey: .pauses)
        points = try container.decode([RunTrackPoint].self, forKey: .points)
        heartRates = try container.decode([Double].self, forKey: .heartRates)
        locationDenied = try container.decode(Bool.self, forKey: .locationDenied)
        healthKitUUID = try container.decodeIfPresent(UUID.self, forKey: .healthKitUUID)
        healthWriteDeferred = try container.decodeIfPresent(Bool.self, forKey: .healthWriteDeferred) ?? false
        intervalSkips = try container.decodeIfPresent([RunIntervalSkip].self, forKey: .intervalSkips) ?? []
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}

/// Un geste « Bloc suivant » : le bloc qu'il termine (son rang dans `IntervalWorkout.blocks`) et l'instant du geste, en temps en
/// mouvement (s). Le geste ne termine que ce bloc, et seulement s'il n'était pas déjà fini : un geste fait juste après la fin d'un
/// bloc ne saute pas le suivant. En JSON, `{"block": 3, "seconds": 95.5}`.
///
/// Les premiers brouillons du fractionné ne gardaient que l'instant, un nombre seul : `blockIndex` est alors `nil`, et le geste
/// termine le bloc en cours à cet instant, comme avant.
public struct RunIntervalSkip: Sendable, Equatable, Codable {
    public var blockIndex: Int?
    public var seconds: Double

    public init(blockIndex: Int?, seconds: Double) {
        self.blockIndex = blockIndex
        self.seconds = seconds
    }

    private enum CodingKeys: String, CodingKey {
        case blockIndex = "block"
        case seconds
    }

    public init(from decoder: any Decoder) throws {
        if let seconds = try? decoder.singleValueContainer().decode(Double.self) {
            self.init(blockIndex: nil, seconds: seconds)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(blockIndex: try container.decodeIfPresent(Int.self, forKey: .blockIndex),
                  seconds: try container.decode(Double.self, forKey: .seconds))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(blockIndex, forKey: .blockIndex)
        try container.encode(seconds, forKey: .seconds)
    }
}
