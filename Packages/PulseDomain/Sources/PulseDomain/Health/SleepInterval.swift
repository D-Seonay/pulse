import Foundation

/// Sleep stage as exposed by Apple Health.
public enum SleepStage: String, Sendable, Codable {
    case inBed
    case awake
    case asleepUnspecified
    case core
    case deep
    case rem

    /// True for the stages during which the user is asleep.
    public var isAsleep: Bool {
        switch self {
        case .asleepUnspecified, .core, .deep, .rem: true
        case .inBed, .awake: false
        }
    }
}

/// A sleep interval of a single stage.
public struct SleepInterval: Sendable, Equatable, Codable {
    public var start: Date
    public var end: Date
    public var stage: SleepStage

    public init(start: Date, end: Date, stage: SleepStage) {
        self.start = start
        self.end = end
        self.stage = stage
    }
}
