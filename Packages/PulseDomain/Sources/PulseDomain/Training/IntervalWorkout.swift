import Foundation

/// La longueur d'un bloc de fractionné : une durée ou une distance, jamais les deux. En JSON, `{"seconds": 90}` ou
/// `{"meters": 400}`.
public enum IntervalLength: Sendable, Equatable, Hashable, Codable {
    case seconds(Int)
    case meters(Int)

    private enum CodingKeys: String, CodingKey {
        case seconds, meters
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let seconds = try container.decodeIfPresent(Int.self, forKey: .seconds) {
            self = .seconds(seconds)
        } else if let meters = try container.decodeIfPresent(Int.self, forKey: .meters) {
            self = .meters(meters)
        } else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Une durée ou une distance est attendue"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .seconds(let seconds): try container.encode(seconds, forKey: .seconds)
        case .meters(let meters): try container.encode(meters, forKey: .meters)
        }
    }
}

/// Un fractionné décrit dans la routine : un échauffement, `repetitions` × (un effort en temps ou en distance, puis une
/// récupération en temps), et un retour au calme. Un échauffement, une récupération ou un retour au calme à zéro n'existent pas.
public struct IntervalWorkout: Sendable, Equatable, Codable {
    public static let warmupMinutesRange = 0...30
    public static let repetitionRange = 1...30
    public static let effortSecondsRange = 15...1_200
    public static let effortMetersRange = 50...5_000
    public static let recoverySecondsRange = 0...600

    /// Ce que l'éditeur propose : 10 min d'échauffement, 6 × 400 m avec 1 min 30 de récupération, 10 min de retour au calme.
    public static let standard = IntervalWorkout(warmupMinutes: 10, repetitions: 6, effort: .meters(400), recoverySeconds: 90,
                                                 cooldownMinutes: 10)

    public var warmupMinutes: Int
    public var repetitions: Int
    public var effort: IntervalLength
    public var recoverySeconds: Int
    public var cooldownMinutes: Int

    public init(warmupMinutes: Int, repetitions: Int, effort: IntervalLength, recoverySeconds: Int, cooldownMinutes: Int) {
        self.warmupMinutes = warmupMinutes
        self.repetitions = repetitions
        self.effort = effort
        self.recoverySeconds = recoverySeconds
        self.cooldownMinutes = cooldownMinutes
    }

    /// Les blocs dans l'ordre de la course. Pas de récupération après le dernier effort : le retour au calme, ou la fin, la remplace.
    public var blocks: [IntervalBlock] {
        let workout = clamped
        var blocks: [IntervalBlock] = []
        if workout.warmupMinutes > 0 {
            blocks.append(IntervalBlock(kind: .warmup, repetition: 0, length: .seconds(workout.warmupMinutes * 60)))
        }
        for repetition in 1...workout.repetitions {
            blocks.append(IntervalBlock(kind: .effort, repetition: repetition, length: workout.effort))
            if repetition < workout.repetitions, workout.recoverySeconds > 0 {
                blocks.append(IntervalBlock(kind: .recovery, repetition: repetition, length: .seconds(workout.recoverySeconds)))
            }
        }
        if workout.cooldownMinutes > 0 {
            blocks.append(IntervalBlock(kind: .cooldown, repetition: 0, length: .seconds(workout.cooldownMinutes * 60)))
        }
        return blocks
    }

    /// L'allure de référence d'une durée estimée (s/km), 6 min/km : le profil ne connaît pas l'allure facile du coureur.
    public static let referencePaceSecondsPerKm = 360

    /// La durée estimée du fractionné (s) : échauffement, efforts, récupérations et retour au calme. Un effort en distance compte
    /// à `paceSecondsPerKm`, par défaut l'allure de référence de 6 min/km.
    public func estimatedSeconds(paceSecondsPerKm: Int = referencePaceSecondsPerKm) -> Int {
        blocks.reduce(0) { total, block in
            switch block.length {
            case .seconds(let seconds): total + seconds
            case .meters(let meters): total + Int((Double(meters) * Double(paceSecondsPerKm) / 1_000).rounded())
            }
        }
    }

    /// La durée estimée du fractionné, arrondie à la minute (voir `estimatedSeconds`).
    public func estimatedMinutes(paceSecondsPerKm: Int = referencePaceSecondsPerKm) -> Int {
        Int((Double(estimatedSeconds(paceSecondsPerKm: paceSecondsPerKm)) / 60).rounded())
    }

    /// Le fractionné ramené dans ses bornes : une saisie hors bornes ne fait jamais planter la course.
    public var clamped: IntervalWorkout {
        let effort: IntervalLength = switch self.effort {
        case .seconds(let seconds): .seconds(Self.clamp(seconds, Self.effortSecondsRange))
        case .meters(let meters): .meters(Self.clamp(meters, Self.effortMetersRange))
        }
        return IntervalWorkout(
            warmupMinutes: Self.clamp(warmupMinutes, Self.warmupMinutesRange), repetitions: Self.clamp(repetitions, Self.repetitionRange),
            effort: effort, recoverySeconds: Self.clamp(recoverySeconds, Self.recoverySecondsRange),
            cooldownMinutes: Self.clamp(cooldownMinutes, Self.warmupMinutesRange))
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

/// La nature d'un bloc de fractionné.
public enum IntervalBlockKind: String, Sendable, Equatable, Codable, CaseIterable {
    case warmup
    case effort
    case recovery
    case cooldown
}

/// Un bloc de la course guidée. `repetition` : le rang de l'effort (et de la récupération qui le suit), à partir de 1 ; 0 pour
/// l'échauffement et le retour au calme.
public struct IntervalBlock: Sendable, Equatable, Codable {
    public var kind: IntervalBlockKind
    public var repetition: Int
    public var length: IntervalLength

    public init(kind: IntervalBlockKind, repetition: Int, length: IntervalLength) {
        self.kind = kind
        self.repetition = repetition
        self.length = length
    }
}

/// Un effort couru : son rang, son temps en mouvement et sa distance GPS (`nil` sans localisation).
public struct RunIntervalEffort: Sendable, Equatable, Codable {
    /// Sous cette distance, l'allure d'un effort n'a pas de sens (m).
    public static let minimumPaceMeters = 50.0

    public var repetition: Int
    public var seconds: Double
    public var distanceMeters: Double?

    public init(repetition: Int, seconds: Double, distanceMeters: Double?) {
        self.repetition = repetition
        self.seconds = seconds
        self.distanceMeters = distanceMeters
    }

    /// L'allure de l'effort (s/km) ; `nil` sans distance ou sous 50 m.
    public var paceSecondsPerKm: Int? {
        guard let distanceMeters, distanceMeters >= Self.minimumPaceMeters, seconds > 0 else { return nil }
        return Int((seconds / distanceMeters * 1_000).rounded())
    }
}
