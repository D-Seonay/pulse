import Foundation

/// The length of an interval block: a duration or a distance, never both. In JSON, `{"seconds": 90}` or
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

/// An intervals run described in the routine: a warm-up, `repetitions` × (an effort in time or distance, then a recovery in
/// time), and a cool-down. A warm-up, recovery or cool-down at zero does not exist.
public struct IntervalWorkout: Sendable, Equatable, Codable {
    public static let warmupMinutesRange = 0...30
    public static let repetitionRange = 1...30
    public static let effortSecondsRange = 15...1_200
    public static let effortMetersRange = 50...5_000
    public static let recoverySecondsRange = 0...600

    /// What the editor suggests: 10 min warm-up, 6 × 400 m with 1 min 30 recovery, 10 min cool-down.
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

    /// The blocks in run order. No recovery after the last effort: the cool-down, or the end, replaces it.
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

    /// The reference pace of an estimated duration (s/km), 6 min/km: the profile does not know the runner's easy pace.
    public static let referencePaceSecondsPerKm = 360

    /// The estimated duration of the intervals (s): warm-up, efforts, recoveries and cool-down. A distance effort counts at
    /// `paceSecondsPerKm`, by default the reference pace of 6 min/km.
    public func estimatedSeconds(paceSecondsPerKm: Int = referencePaceSecondsPerKm) -> Int {
        blocks.reduce(0) { total, block in
            switch block.length {
            case .seconds(let seconds): total + seconds
            case .meters(let meters): total + Int((Double(meters) * Double(paceSecondsPerKm) / 1_000).rounded())
            }
        }
    }

    /// The estimated duration of the intervals, rounded to the minute (see `estimatedSeconds`).
    public func estimatedMinutes(paceSecondsPerKm: Int = referencePaceSecondsPerKm) -> Int {
        Int((Double(estimatedSeconds(paceSecondsPerKm: paceSecondsPerKm)) / 60).rounded())
    }

    /// The intervals brought back within their bounds: an out-of-bounds input never crashes the run.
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

/// The kind of an interval block.
public enum IntervalBlockKind: String, Sendable, Equatable, Codable, CaseIterable {
    case warmup
    case effort
    case recovery
    case cooldown
}

/// A block of the guided run. `repetition`: the index of the effort (and of the recovery that follows it), starting at 1; 0 for
/// the warm-up and the cool-down.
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

/// A run effort: its index, its moving time and its GPS distance (`nil` without location).
public struct RunIntervalEffort: Sendable, Equatable, Codable {
    /// Below this distance, the pace of an effort makes no sense (m).
    public static let minimumPaceMeters = 50.0

    public var repetition: Int
    public var seconds: Double
    public var distanceMeters: Double?

    public init(repetition: Int, seconds: Double, distanceMeters: Double?) {
        self.repetition = repetition
        self.seconds = seconds
        self.distanceMeters = distanceMeters
    }

    /// The pace of the effort (s/km); `nil` without distance or below 50 m.
    public var paceSecondsPerKm: Int? {
        guard let distanceMeters, distanceMeters >= Self.minimumPaceMeters, seconds > 0 else { return nil }
        return Int((seconds / distanceMeters * 1_000).rounded())
    }
}
