import Foundation

/// A range of a single stage in a reconstructed night: awake, asleep with no stage, light, deep or REM.
public struct SleepSegment: Sendable, Equatable, Codable {
    public var start: Date
    public var end: Date
    public var stage: SleepStage

    public init(start: Date, end: Date, stage: SleepStage) {
        self.start = start
        self.end = end
        self.stage = stage
    }
}

/// A sleep block counted in the night but separate from the main block (a late afternoon nap, for example).
public struct SleepBlock: Sendable, Equatable, Codable {
    public var start: Date
    public var end: Date
    public var asleepMinutes: Int

    public init(start: Date, end: Date, asleepMinutes: Int) {
        self.start = start
        self.end = end
        self.asleepMinutes = asleepMinutes
    }
}

/// A night reconstructed stage by stage, attached to the wake-up day like `NightSample`.
///
/// Asleep minutes (`asleepMinutes`, and the four stages that add up to it) count all blocks of the night, like the score; falling
/// asleep, waking up, segments, awake time and wake-ups only cover the main block.
public struct NightSleep: Sendable, Equatable, Codable {
    /// Local midnight of the wake-up day.
    public var day: Date
    public var fellAsleep: Date
    public var wokeUp: Date
    /// The segments of the main block, sorted and non-overlapping; a gap with no data has no segment.
    public var segments: [SleepSegment]
    public var otherBlocks: [SleepBlock]
    public var asleepMinutes: Int
    public var deepMinutes: Int
    public var coreMinutes: Int
    public var remMinutes: Int
    public var unspecifiedMinutes: Int
    public var awakeMinutes: Int
    public var awakenings: Int
    /// True if the source gives at least one stage (light, deep or REM).
    public var hasStages: Bool

    public init(day: Date, fellAsleep: Date, wokeUp: Date, segments: [SleepSegment], otherBlocks: [SleepBlock], asleepMinutes: Int,
                deepMinutes: Int, coreMinutes: Int, remMinutes: Int, unspecifiedMinutes: Int, awakeMinutes: Int, awakenings: Int,
                hasStages: Bool) {
        self.day = day
        self.fellAsleep = fellAsleep
        self.wokeUp = wokeUp
        self.segments = segments
        self.otherBlocks = otherBlocks
        self.asleepMinutes = asleepMinutes
        self.deepMinutes = deepMinutes
        self.coreMinutes = coreMinutes
        self.remMinutes = remMinutes
        self.unspecifiedMinutes = unspecifiedMinutes
        self.awakeMinutes = awakeMinutes
        self.awakenings = awakenings
        self.hasStages = hasStages
    }
}
