import Foundation

// Messages échangés entre l'iPhone et la montre (spec V2c §5.2 et §5.3). Types purs, sans dépendance : les valeurs de charge restent en
// kilogrammes sur le fil, la conversion en livres se fait à l'affichage.

/// Miroir de `SetType` (PulseDomain), pour ne pas dépendre du paquet.
public enum WatchSetKind: String, Sendable, Equatable, Codable {
    case warmup, working, drop, failure
}

/// Miroir de `LoadKind` (PulseDomain).
public enum WatchLoadKind: String, Sendable, Equatable, Codable {
    case external, bodyweight, assisted
}

/// Unité d'affichage de la charge, choisie dans les réglages de l'iPhone.
public enum WatchWeightUnit: String, Sendable, Equatable, Codable {
    case kg, lb
}

/// La série à faire. Les valeurs sont les valeurs effectives : modifiées, sinon proposées.
public struct WatchSet: Sendable, Equatable, Codable {
    public var setID: UUID
    public var exerciseName: String
    public var number: Int
    public var count: Int
    public var kind: WatchSetKind
    public var load: WatchLoadKind
    public var tracksDuration: Bool
    public var weightKg: Double?
    public var reps: Int?
    public var durationSeconds: Int?
    public var isEdited: Bool
    public var incrementKg: Double
    /// Dernière série validée de l'exercice : point de départ de la couronne.
    public var lastWeightKg: Double?
    public var lastReps: Int?
    public var lastDurationSeconds: Int?

    public init(
        setID: UUID, exerciseName: String, number: Int, count: Int, kind: WatchSetKind, load: WatchLoadKind, tracksDuration: Bool,
        weightKg: Double?, reps: Int?, durationSeconds: Int?, isEdited: Bool, incrementKg: Double,
        lastWeightKg: Double?, lastReps: Int?, lastDurationSeconds: Int?
    ) {
        self.setID = setID
        self.exerciseName = exerciseName
        self.number = number
        self.count = count
        self.kind = kind
        self.load = load
        self.tracksDuration = tracksDuration
        self.weightKg = weightKg
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.isEdited = isEdited
        self.incrementKg = incrementKg
        self.lastWeightKg = lastWeightKg
        self.lastReps = lastReps
        self.lastDurationSeconds = lastDurationSeconds
    }
}

public struct WatchRest: Sendable, Equatable, Codable {
    public var startedAt: Date
    public var endsAt: Date
    public var nextSet: String?

    public init(startedAt: Date, endsAt: Date, nextSet: String?) {
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.nextSet = nextSet
    }
}

public enum WatchSessionEnding: Sendable, Equatable, Codable {
    case finished(endedAt: Date)
    case abandoned
}

public struct WatchSessionState: Sendable, Equatable, Codable {
    public var sessionID: UUID
    /// Date de publication par l'iPhone, strictement croissante : la montre ignore un état plus ancien que le sien.
    public var revision: Date
    public var title: String
    public var startedAt: Date
    public var lastActionAt: Date
    /// nil : toutes les séries sont faites.
    public var current: WatchSet?
    public var rest: WatchRest?
    public var doneSets: Int
    public var plannedSets: Int
    public var weightUnit: WatchWeightUnit
    public var ending: WatchSessionEnding?

    public init(
        sessionID: UUID, revision: Date, title: String, startedAt: Date, lastActionAt: Date, current: WatchSet?, rest: WatchRest?,
        doneSets: Int, plannedSets: Int, weightUnit: WatchWeightUnit, ending: WatchSessionEnding?
    ) {
        self.sessionID = sessionID
        self.revision = revision
        self.title = title
        self.startedAt = startedAt
        self.lastActionAt = lastActionAt
        self.current = current
        self.rest = rest
        self.doneSets = doneSets
        self.plannedSets = plannedSets
        self.weightUnit = weightUnit
        self.ending = ending
    }
}

/// Commande de la montre. Chacune vise une série ou un repos précis : une commande en retard ne fait rien.
public enum WatchCommand: Sendable, Equatable, Codable {
    case validate(setID: UUID, weightKg: Double?, reps: Int?, durationSeconds: Int?)
    case restMinus30(restStartedAt: Date)
    case restPlus30(restStartedAt: Date)
    case skipRest(restStartedAt: Date)
}

/// Situation de la séance HealthKit de la montre, jointe à chaque commande et à chaque demande d'état.
public enum WatchWorkoutStatus: Sendable, Equatable, Codable {
    case none
    case running(beganAt: Date)
}

/// Compte rendu de la montre, par transferUserInfo. La FC ne sert qu'au récap, elle n'est jamais stockée.
public struct WatchWorkoutReport: Sendable, Equatable, Codable {
    public enum Outcome: Sendable, Equatable, Codable {
        case saved(workoutID: UUID)
        case discarded
    }

    public var sessionID: UUID
    public var outcome: Outcome
    public var averageHeartRate: Double?
    public var maxHeartRate: Double?

    public init(sessionID: UUID, outcome: Outcome, averageHeartRate: Double?, maxHeartRate: Double?) {
        self.sessionID = sessionID
        self.outcome = outcome
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
    }
}

public enum WatchMessage: Sendable, Equatable, Codable {
    /// iPhone vers montre ; nil : aucune séance.
    case state(WatchSessionState?)
    /// Montre vers iPhone.
    case requestState(workout: WatchWorkoutStatus)
    /// Montre vers iPhone, la réponse est un `.state`.
    case command(WatchCommand, workout: WatchWorkoutStatus)
    /// Montre vers iPhone, par transferUserInfo.
    case workoutReport(WatchWorkoutReport)
    /// iPhone vers montre, par transferUserInfo : l'iPhone ne peut pas supprimer un entraînement écrit par l'app montre.
    case deleteWorkout(UUID)
}
