import Foundation
import PulseDomain

/// What the voice says when the pace leaves the target: « Ralentis » on an easy or long outing, « Trop rapide » or « Trop
/// lent » during an intervals effort. The range is repeated.
public enum RunPaceAlert: Sendable, Equatable {
    case slowDown(RunPaceRange)
    case tooFast(RunPaceRange)
    case tooSlow(RunPaceRange)
}

/// What the run measures of the pace at a given moment, to compare it with the target.
public enum RunPaceReading: Sendable, Equatable {
    /// An outing held at a steady pace: the rolling pace of the current km (the one on screen), `nil` with no pace.
    case steady(pace: Int?)
    /// An intervals effort: its index in the blocks, the time spent in it (s) and its pace since its start (`nil` under
    /// 50 m).
    case effort(index: Int, elapsed: Double, pace: Int?)
    /// Nothing to watch: warm-up, recovery, cool-down, intervals finished or no distance.
    case idle
}

/// Decides when to announce an off-target pace. Pure computation on moving time, with no clock:
/// - easy or long outing: faster than the fast bound for 60 s in a row; slower is never announced;
/// - intervals effort: at most one announcement per effort, after its first 30 seconds, too fast or too slow;
/// - never two pace announcements less than 3 min apart.
/// The service only queries it when there is nothing else to say: the pace announcement covers neither a km nor a block.
public struct RunPaceCoach: Sendable, Equatable {
    /// The time in a row above the easy pace before saying « Ralentis » (s).
    public static let steadyDelay = 60.0
    /// The time given to an effort to find its pace (s).
    public static let effortDelay = 30.0
    /// The minimum gap between two pace announcements (s).
    public static let minimumGap = 180.0

    /// The start of the current run of too-fast paces (moving time); `nil` when in the target.
    public private(set) var fastSince: Double?
    /// The last pace announcement (moving time).
    public private(set) var lastAlertAt: Double?
    /// The index of the last effort announced.
    public private(set) var alertedEffort: Int?

    public init() {}

    /// The announcement due at `movingSeconds` for the given reading; `nil` otherwise. An announcement made is remembered.
    public mutating func alert(target: RunPaceTarget, reading: RunPaceReading, movingSeconds: Double) -> RunPaceAlert? {
        let range = target.range
        switch (target.kind, reading) {
        case (.steady, .steady(let pace)):
            guard let pace, range.isFaster(pace) else {
                fastSince = nil
                return nil
            }
            let since = fastSince ?? movingSeconds
            fastSince = since
            guard movingSeconds - since >= Self.steadyDelay, isQuiet(at: movingSeconds) else { return nil }
            lastAlertAt = movingSeconds
            fastSince = nil
            return .slowDown(range)
        case (.effort, .effort(let index, let elapsed, let pace)):
            guard alertedEffort != index, elapsed >= Self.effortDelay, let pace, isQuiet(at: movingSeconds) else { return nil }
            let alert: RunPaceAlert? = range.isFaster(pace) ? .tooFast(range) : range.isSlower(pace) ? .tooSlow(range) : nil
            if alert != nil {
                alertedEffort = index
                lastAlertAt = movingSeconds
            }
            return alert
        default:
            fastSince = nil
            return nil
        }
    }

    /// A pause cuts the run of too-fast paces: it starts again from zero on resume.
    public mutating func pause() {
        fastSince = nil
    }

    private func isQuiet(at movingSeconds: Double) -> Bool {
        lastAlertAt.map { movingSeconds - $0 >= Self.minimumGap } ?? true
    }
}
