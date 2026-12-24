import Foundation
import PulseDomain

/// What the run announces aloud: a km passed, half of the target, the target reached, and for guided intervals
/// each block change and the end, and a pace outside the target.
public enum RunAnnouncementEvent: Sendable, Equatable {
    case kilometer(Int, movingSeconds: Int, splitSeconds: Int)
    case halfTarget
    case targetReached
    /// The intervals workout enters `block` (« Effort 3 sur 8, 400 mètres »); `effortPace`: the pace of the effort that just
    /// finished (s/km), if there is one and its distance is known.
    case intervalBlock(IntervalBlock, repetitions: Int, effortPace: Int?)
    /// The last block of the intervals workout is finished.
    case intervalsFinished(effortPace: Int?)
    /// The pace leaves the target (`RunPaceCoach`).
    case pace(RunPaceAlert)

    /// The announcement of the block `progress` is in: the current block, or the end of the intervals workout.
    public static func interval(_ progress: IntervalProgress) -> RunAnnouncementEvent {
        guard let current = progress.current else { return .intervalsFinished(effortPace: progress.finishedEffortPace) }
        return .intervalBlock(current.block, repetitions: progress.repetitions, effortPace: progress.finishedEffortPace)
    }

    /// The events to say when the run goes from `previous` to `current` (target progress and km).
    /// A km passed comes before `halfTarget` and `targetReached`.
    public static func events(kilometer: Int?, splits: [RunSplit], movingSeconds: Double,
                              previousProgress: Double?, progress: Double?) -> [RunAnnouncementEvent] {
        var events: [RunAnnouncementEvent] = []
        if let kilometer, kilometer >= 1, splits.indices.contains(kilometer - 1) {
            events.append(.kilometer(
                kilometer, movingSeconds: Int(movingSeconds.rounded()), splitSeconds: Int(splits[kilometer - 1].seconds.rounded())))
        }
        if let previousProgress, let progress {
            if previousProgress < 0.5, progress >= 0.5 { events.append(.halfTarget) }
            if previousProgress < 1, progress >= 1 { events.append(.targetReached) }
        }
        return events
    }
}
