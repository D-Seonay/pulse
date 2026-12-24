import Foundation
import PulseDomain

/// Rebuilds a night stage by stage from the raw Apple Health intervals (sleep spec §6.1).
///
/// The attachment is the one from `NightAggregator` (`NightWindow`): asleep and deep minutes equal those of the score.
/// When two sources overlap, each slice takes the highest-priority stage that covers it:
/// deep > REM > light > asleep without stage > awake.
public struct NightSleepBuilder: Sendable {
    /// The minimum duration of an awake range to count as an awakening.
    public static let minimumAwakening: TimeInterval = 120
    /// Beyond this gap without sleep, two asleep ranges belong to two distinct blocks.
    public static let blockGap: TimeInterval = 3600

    private let calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    /// The night whose wake-up falls on day `day` (local midnight), or `nil` with no attached asleep interval.
    public func night(for day: Date, sleep: [SleepInterval]) -> NightSleep? {
        let asleep = NightWindow.retainedAsleep(for: day, in: sleep, calendar: calendar)
        guard let spanStart = asleep.map(\.start).min(), let spanEnd = asleep.map(\.end).max() else { return nil }
        let awake = sleep.compactMap { interval -> SleepInterval? in
            guard interval.stage == .awake else { return nil }
            let start = max(interval.start, spanStart)
            let end = min(interval.end, spanEnd)
            return end > start ? SleepInterval(start: start, end: end, stage: .awake) : nil
        }
        let segments = Self.resolve(asleep + awake)
        let blocks = Self.blocks(of: segments)
        guard let mainIndex = Self.mainBlockIndex(blocks), let first = blocks[mainIndex].first,
              let last = blocks[mainIndex].last else { return nil }
        let main = blocks[mainIndex]
        let minutes = Self.stageMinutes(blocks.flatMap { $0 })
        let mainAwake = main.filter { $0.stage == .awake }
        let others = blocks.indices.filter { $0 != mainIndex }.compactMap { index -> SleepBlock? in
            guard let start = blocks[index].first?.start, let end = blocks[index].last?.end else { return nil }
            return SleepBlock(start: start, end: end, asleepMinutes: Self.rounded(Self.asleepSeconds(blocks[index])))
        }
        return NightSleep(
            day: day, fellAsleep: first.start, wokeUp: last.end, segments: main, otherBlocks: others,
            asleepMinutes: minutes.asleep, deepMinutes: minutes.deep, coreMinutes: minutes.core, remMinutes: minutes.rem,
            unspecifiedMinutes: minutes.unspecified,
            awakeMinutes: Self.rounded(mainAwake.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }),
            awakenings: mainAwake.filter { $0.end.timeIntervalSince($0.start) >= Self.minimumAwakening }.count,
            hasStages: segments.contains { [.core, .deep, .rem].contains($0.stage) })
    }

    // MARK: - Slices

    private static func priority(_ stage: SleepStage) -> Int {
        switch stage {
        case .deep: 5
        case .rem: 4
        case .core: 3
        case .asleepUnspecified: 2
        case .awake: 1
        case .inBed: 0
        }
    }

    /// Cuts at the bounds of all intervals; each slice takes the highest-priority stage that covers it, then contiguous slices of
    /// the same stage are merged. A slice that nothing covers is a gap without data: no segment.
    private static func resolve(_ intervals: [SleepInterval]) -> [SleepSegment] {
        let bounds = Array(Set(intervals.flatMap { [$0.start, $0.end] })).sorted()
        var segments: [SleepSegment] = []
        for (lower, upper) in zip(bounds, bounds.dropFirst()) {
            let covering = intervals.filter { $0.start <= lower && $0.end >= upper }
            guard let stage = covering.map(\.stage).max(by: { priority($0) < priority($1) }) else { continue }
            if let previous = segments.last, previous.stage == stage, previous.end == lower {
                segments[segments.count - 1].end = upper
            } else {
                segments.append(SleepSegment(start: lower, end: upper, stage: stage))
            }
        }
        return segments
    }

    // MARK: - Blocks

    /// Groups the segments into blocks separated by more than `blockGap` without sleep. Each block starts and ends with an asleep
    /// segment; awake time outside any block is dropped.
    private static func blocks(of segments: [SleepSegment]) -> [[SleepSegment]] {
        var blocks: [[SleepSegment]] = []
        var current: [SleepSegment] = []
        var pendingAwake: [SleepSegment] = []
        for segment in segments {
            if segment.stage == .awake {
                if !current.isEmpty { pendingAwake.append(segment) }
                continue
            }
            if let lastAsleep = current.last, segment.start.timeIntervalSince(lastAsleep.end) > blockGap {
                blocks.append(current)
                current = []
                pendingAwake = []
            }
            current += pendingAwake
            pendingAwake = []
            current.append(segment)
        }
        if !current.isEmpty { blocks.append(current) }
        return blocks
    }

    /// The block with the most asleep seconds; on a tie, the latest (the closest to wake-up).
    private static func mainBlockIndex(_ blocks: [[SleepSegment]]) -> Int? {
        var best: Int?
        for index in blocks.indices {
            if let current = best, asleepSeconds(blocks[index]) < asleepSeconds(blocks[current]) { continue }
            best = index
        }
        return best
    }

    private static func asleepSeconds(_ segments: [SleepSegment]) -> TimeInterval {
        segments.filter { $0.stage.isAsleep }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
    }

    // MARK: - Minutes

    private struct StageMinutes {
        var asleep = 0
        var deep = 0
        var core = 0
        var rem = 0
        var unspecified = 0
    }

    /// The minutes of each asleep stage; the total is rounded once, as in `NightAggregator`. Deep sleep is never adjusted: the
    /// rounding remainder goes to the longest of the other stages (in seconds), so that the sum equals the total without any stage
    /// going below zero.
    private static func stageMinutes(_ segments: [SleepSegment]) -> StageMinutes {
        func seconds(_ stage: SleepStage) -> TimeInterval {
            segments.filter { $0.stage == stage }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
        }
        var minutes = StageMinutes()
        minutes.asleep = rounded(asleepSeconds(segments))
        minutes.deep = rounded(seconds(.deep))
        minutes.rem = rounded(seconds(.rem))
        minutes.unspecified = rounded(seconds(.asleepUnspecified))
        minutes.core = rounded(seconds(.core))
        let residue = minutes.asleep - (minutes.deep + minutes.core + minutes.rem + minutes.unspecified)
        let longest = [SleepStage.core, .asleepUnspecified, .rem].max { seconds($0) < seconds($1) }
        guard residue != 0, let longest, seconds(longest) > 0 else { return minutes }
        switch longest {
        case .core: minutes.core = max(0, minutes.core + residue)
        case .asleepUnspecified: minutes.unspecified = max(0, minutes.unspecified + residue)
        default: minutes.rem = max(0, minutes.rem + residue)
        }
        return minutes
    }

    private static func rounded(_ seconds: TimeInterval) -> Int {
        Int((seconds / 60).rounded())
    }
}
