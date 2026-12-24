import Foundation
import PulseDomain

/// The time of a run, pauses removed.
public enum RunClock {
    /// Moving seconds between `start` and `date`, pauses removed (an open pause runs until `date`).
    public static func movingSeconds(from start: Date, pauses: [RunPause], at date: Date) -> Double {
        var seconds = date.timeIntervalSince(start)
        for pause in pauses {
            let from = max(pause.start, start)
            let until = min(pause.end ?? date, date)
            if until > from { seconds -= until.timeIntervalSince(from) }
        }
        return max(0, seconds)
    }
}
