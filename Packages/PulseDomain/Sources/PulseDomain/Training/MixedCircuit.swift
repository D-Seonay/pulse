import Foundation

/// The target of one step of a mixed circuit: a distance, a number of repetitions or a duration. Coded with a single key,
/// like `IntervalLength`: `{"meters": 1000}`, `{"reps": 100}` or `{"seconds": 60}`.
public enum MixedTarget: Sendable, Equatable, Hashable, Codable {
    case meters(Double)
    case reps(Int)
    case seconds(Int)

    private enum CodingKeys: String, CodingKey {
        case meters, reps, seconds
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let meters = try container.decodeIfPresent(Double.self, forKey: .meters) {
            self = .meters(meters)
        } else if let reps = try container.decodeIfPresent(Int.self, forKey: .reps) {
            self = .reps(reps)
        } else if let seconds = try container.decodeIfPresent(Int.self, forKey: .seconds) {
            self = .seconds(seconds)
        } else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "A distance, repetitions or a duration is expected"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .meters(let meters): try container.encode(meters, forKey: .meters)
        case .reps(let reps): try container.encode(reps, forKey: .reps)
        case .seconds(let seconds): try container.encode(seconds, forKey: .seconds)
        }
    }
}

/// One step of a mixed circuit: an exercise, its target and an optional load.
public struct MixedStep: Sendable, Equatable, Hashable, Codable {
    public var exerciseID: String
    public var target: MixedTarget
    public var loadKg: Double?

    public init(exerciseID: String, target: MixedTarget, loadKg: Double? = nil) {
        self.exerciseID = exerciseID
        self.target = target
        self.loadKg = loadKg
    }

    private enum CodingKeys: String, CodingKey {
        case exerciseID = "exercise"
        case target, loadKg
    }

    /// Whether the step is a run (the exercise is `MixedCircuit.runExerciseID`).
    public var isRun: Bool { exerciseID == MixedCircuit.runExerciseID }
}

/// A step placed in the unrolled circuit: its round (1-based) and its index in `MixedCircuit.steps` (0-based).
public struct MixedStepPosition: Sendable, Equatable, Hashable, Codable {
    public var round: Int
    public var index: Int
    public var step: MixedStep

    public init(round: Int, index: Int, step: MixedStep) {
        self.round = round
        self.index = index
        self.step = step
    }
}

/// A mixed day (Hyrox style): `rounds` × `steps`, timed by one continuous stopwatch.
public struct MixedCircuit: Sendable, Equatable, Hashable, Codable {
    public static let runExerciseID = "running"
    public static let roundRange = 1...8
    public static let stepRange = 2...16

    public var rounds: Int
    public var steps: [MixedStep]

    public init(rounds: Int, steps: [MixedStep]) {
        self.rounds = rounds
        self.steps = steps
    }

    /// Every step of every round, round by round.
    public var sequence: [MixedStepPosition] {
        guard rounds > 0 else { return [] }
        return (1...rounds).flatMap { round in
            steps.enumerated().map { MixedStepPosition(round: round, index: $0.offset, step: $0.element) }
        }
    }

    /// The total distance of the run steps over all rounds (m).
    public var runMeters: Double {
        let perRound = steps.reduce(0.0) { total, step in
            guard step.isRun, case .meters(let meters) = step.target else { return total }
            return total + meters
        }
        return perRound * Double(max(rounds, 0))
    }

    /// A rough duration (min): 6 per run kilometre and 4 per station, over all rounds.
    public var estimatedMinutes: Int {
        let stations = sequence.filter { !$0.step.isRun }.count
        return Int((runMeters / 1_000 * 6 + Double(stations * 4)).rounded())
    }

    /// A copy with the load of one step changed; an index out of range leaves the circuit as it is.
    public func withLoad(_ kg: Double?, forStepAt index: Int) -> MixedCircuit {
        guard steps.indices.contains(index) else { return self }
        var copy = self
        copy.steps[index].loadKg = kg
        return copy
    }
}
