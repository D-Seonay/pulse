import Foundation
import PulseDomain

/// A completed step of a mixed day and the time it took (pauses removed).
public struct MixedSplit: Sendable, Equatable {
    public var position: MixedStepPosition
    public var seconds: Double

    public init(position: MixedStepPosition, seconds: Double) {
        self.position = position
        self.seconds = seconds
    }
}

/// Where a mixed day stands at a given moment.
public struct MixedProgress: Sendable, Equatable {
    public var totalSeconds: Double
    /// Index in `circuit.sequence`; `nil` when every step is done.
    public var currentIndex: Int?
    /// 0 when every step is done.
    public var currentStepSeconds: Double
    /// The completed steps, in order.
    public var splits: [MixedSplit]
    /// Sum of the run splits.
    public var runSeconds: Double
    /// Sum of the station splits.
    public var stationSeconds: Double

    public init(totalSeconds: Double, currentIndex: Int?, currentStepSeconds: Double, splits: [MixedSplit],
                runSeconds: Double, stationSeconds: Double) {
        self.totalSeconds = totalSeconds
        self.currentIndex = currentIndex
        self.currentStepSeconds = currentStepSeconds
        self.splits = splits
        self.runSeconds = runSeconds
        self.stationSeconds = stationSeconds
    }
}

/// The pure clock of a mixed day: one stopwatch, the steps cut by « next step » taps stored in moving seconds.
public enum MixedTimeline {
    public static let minimumStepSeconds: Double = 2

    /// The progress at `date`. The total stops at the last step end once every step is done; with an open pause, the total and
    /// the current step freeze at the start of the pause.
    public static func progress(of draft: MixedDraft, at date: Date) -> MixedProgress {
        let sequence = draft.circuit.sequence
        let ends = Array(draft.stepEnds.prefix(sequence.count))
        var previous = 0.0
        var splits: [MixedSplit] = []
        for (position, end) in zip(sequence, ends) {
            splits.append(MixedSplit(position: position, seconds: max(0, end - previous)))
            previous = end
        }
        let runSeconds = splits.filter { $0.position.step.isRun }.reduce(0) { $0 + $1.seconds }
        let stationSeconds = splits.filter { !$0.position.step.isRun }.reduce(0) { $0 + $1.seconds }
        let isDone = ends.count >= sequence.count
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        return MixedProgress(totalSeconds: isDone ? previous : max(moving, previous),
                             currentIndex: isDone ? nil : ends.count,
                             currentStepSeconds: isDone ? 0 : max(0, moving - previous),
                             splits: splits, runSeconds: runSeconds, stationSeconds: stationSeconds)
    }

    /// The draft with one more step end at `date`, or `nil` if the tap falls less than 2 s after the previous end (or the start),
    /// while paused, or when every step is done.
    public static func advancing(_ draft: MixedDraft, at date: Date) -> MixedDraft? {
        guard draft.stepEnds.count < draft.circuit.sequence.count,
              draft.pauses.last?.end != nil || draft.pauses.isEmpty else { return nil }
        let moving = RunClock.movingSeconds(from: draft.startedAt, pauses: draft.pauses, at: date)
        guard moving - (draft.stepEnds.last ?? 0) >= minimumStepSeconds else { return nil }
        var copy = draft
        copy.stepEnds.append(moving)
        return copy
    }

    /// The draft without its last step end; `nil` when none.
    public static func undoing(_ draft: MixedDraft) -> MixedDraft? {
        guard !draft.stepEnds.isEmpty else { return nil }
        var copy = draft
        copy.stepEnds.removeLast()
        return copy
    }
}
