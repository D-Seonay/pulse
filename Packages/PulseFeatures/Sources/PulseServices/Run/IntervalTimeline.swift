import Foundation
import PulseDomain

/// An intervals block as it is run: its index in `IntervalWorkout.blocks`, its start and, once finished, its end,
/// in moving time and in cumulative distance.
public struct IntervalSpan: Sendable, Equatable {
    public var index: Int
    public var block: IntervalBlock
    public var startSeconds: Double
    public var startMeters: Double
    /// `nil` while the block is in progress.
    public var endSeconds: Double?
    public var endMeters: Double?

    public init(index: Int, block: IntervalBlock, startSeconds: Double, startMeters: Double, endSeconds: Double? = nil,
                endMeters: Double? = nil) {
        self.index = index
        self.block = block
        self.startSeconds = startSeconds
        self.startMeters = startMeters
        self.endSeconds = endSeconds
        self.endMeters = endMeters
    }
}

/// Where an intervals workout stands at a moment of the run: the blocks already run, the current one (`nil` once finished) and
/// the distance at that moment.
public struct IntervalProgress: Sendable, Equatable {
    public var blocks: [IntervalBlock]
    public var repetitions: Int
    /// The blocks started, in order; the last one is open until the intervals workout is finished.
    public var spans: [IntervalSpan]
    /// The cumulative distance at the moment of the computation; 0 with no point.
    public var distanceMeters: Double
    /// False with no point kept: the distance of a block is not known.
    public var hasDistance: Bool
    /// The moving time of the computation.
    public var lastSeconds: Double

    public var blockCount: Int { blocks.count }

    /// The current block; `nil` once the last block is finished.
    public var current: IntervalSpan? {
        spans.last.flatMap { $0.endSeconds == nil ? $0 : nil }
    }

    public var isFinished: Bool { current == nil }

    /// The block after the current one; `nil` for the last block or once finished.
    public var next: IntervalBlock? {
        guard let current, blocks.indices.contains(current.index + 1) else { return nil }
        return blocks[current.index + 1]
    }

    /// The distance covered in `span`: up to its end, or up to now for the current block.
    public func coveredMeters(of span: IntervalSpan) -> Double {
        max(0, (span.endMeters ?? distanceMeters) - span.startMeters)
    }

    /// What is left of the current block if it is measured in distance; `nil` with no known distance or for a timed block.
    public var remainingMeters: Double? {
        guard let current, case .meters(let meters) = current.block.length, hasDistance else { return nil }
        return max(0, Double(meters) - coveredMeters(of: current))
    }

    /// What is left of the current block at the moving time `movingSeconds`, if it is measured in time.
    public func remainingSeconds(at movingSeconds: Double) -> Double? {
        guard let current, case .seconds(let seconds) = current.block.length else { return nil }
        return max(0, current.startSeconds + Double(seconds) - movingSeconds)
    }

    /// The efforts started, the current effort included, with their time and distance (`nil` with no distance).
    public func efforts(hasDistance: Bool) -> [RunIntervalEffort] {
        spans.filter { $0.block.kind == .effort }.compactMap { span in
            let end = span.endSeconds ?? lastSeconds
            guard end > span.startSeconds else { return nil }
            return RunIntervalEffort(repetition: span.block.repetition, seconds: end - span.startSeconds,
                                     distanceMeters: hasDistance ? coveredMeters(of: span) : nil)
        }
    }

    /// The pace of the effort that just finished, right before the current block (or last, once finished); `nil` if it
    /// was not an effort or with no distance.
    public var finishedEffortPace: Int? {
        let finished = current == nil ? spans.last : spans.dropLast().last
        guard hasDistance, let last = finished, last.block.kind == .effort, let end = last.endSeconds else { return nil }
        return RunIntervalEffort(repetition: last.block.repetition, seconds: end - last.startSeconds,
                                 distanceMeters: coveredMeters(of: last)).paceSecondsPerKm
    }
}

/// Moves an intervals workout forward block by block. Pure computation: the current block depends only on the workout, the points (moving
/// time and cumulative distance), the « Bloc suivant » taps (each with its block) and the moving time. It is
/// recomputed identically after a crash, from the draft, and a pause freezes it, since neither the moving time nor the distance
/// moves.
public enum IntervalTimeline {
    /// A timed block ends at its duration; a distance block when the cumulative distance reaches its start plus its length
    /// (moment interpolated between two points); either one at the first « Bloc suivant » tap that targets it, made after its
    /// start and before its end. A block ends at the moment its end is reached: the next one starts there.
    public static func progress(of workout: IntervalWorkout, samples: [RunSegmentSample], skips: [RunIntervalSkip],
                                movingSeconds: Double) -> IntervalProgress {
        let blocks = workout.blocks
        let distance = DistanceTimeline(samples: samples)
        var spans: [IntervalSpan] = []
        var start = 0.0
        for (index, block) in blocks.enumerated() {
            let startMeters = distance.meters(at: start)
            let natural: Double? = switch block.length {
            case .seconds(let seconds): start + Double(seconds)
            case .meters(let meters): distance.seconds(reaching: startMeters + Double(meters))
            }
            let skipped = skipEnd(of: index, start: start, natural: natural, skips: skips, movingSeconds: movingSeconds)
            guard let finished = skipped ?? natural, finished <= movingSeconds else {
                spans.append(IntervalSpan(index: index, block: block, startSeconds: start, startMeters: startMeters))
                break
            }
            spans.append(IntervalSpan(index: index, block: block, startSeconds: start, startMeters: startMeters,
                                      endSeconds: finished, endMeters: distance.meters(at: finished)))
            start = finished
        }
        return IntervalProgress(blocks: blocks, repetitions: workout.clamped.repetitions, spans: spans,
                                distanceMeters: distance.meters(at: movingSeconds), hasDistance: !samples.isEmpty,
                                lastSeconds: movingSeconds)
    }

    /// The moment of the first tap that ends block `index`, started at `start` and finished by itself at `natural` (`nil` while
    /// its distance is not covered); `nil` with no tap for it. A tap only counts if made after the start of the block and before
    /// its end: tapped just after the end of a block (screen one second late, GPS point timestamped before the tap), it does not
    /// end the next block. A tap without a block, from an old draft, targets the current block at its moment.
    private static func skipEnd(of index: Int, start: Double, natural: Double?, skips: [RunIntervalSkip],
                                movingSeconds: Double) -> Double? {
        skips.filter { skip in
            (skip.blockIndex ?? index) == index && skip.seconds > start && skip.seconds <= movingSeconds
                && skip.seconds < (natural ?? .infinity)
        }.map(\.seconds).min()
    }
}

/// The cumulative distance as a function of moving time, interpolated between the points kept.
private struct DistanceTimeline {
    let samples: [RunSegmentSample]

    /// The distance at moment `seconds`: 0 before the first point, the last distance after the last one.
    func meters(at seconds: Double) -> Double {
        guard let upper = samples.firstIndex(where: { $0.seconds >= seconds }) else { return samples.last?.meters ?? 0 }
        guard upper > 0 else { return samples[upper].seconds == seconds ? samples[upper].meters : 0 }
        let low = samples[upper - 1]
        let high = samples[upper]
        guard high.seconds > low.seconds else { return high.meters }
        return low.meters + (seconds - low.seconds) / (high.seconds - low.seconds) * (high.meters - low.meters)
    }

    /// The moment when the distance reaches `meters`; `nil` if it is not there yet.
    func seconds(reaching meters: Double) -> Double? {
        guard let upper = samples.firstIndex(where: { $0.meters >= meters }) else { return nil }
        guard upper > 0 else { return samples[upper].seconds }
        let low = samples[upper - 1]
        let high = samples[upper]
        guard high.meters > low.meters else { return high.seconds }
        return low.seconds + (meters - low.meters) / (high.meters - low.meters) * (high.seconds - low.seconds)
    }
}
