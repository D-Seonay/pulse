import Foundation
import PulseServices
import SwiftUI

/// The cadence of the « Reprendre la séance » banner (#291): every second until the end of the rest, for the ring and the exit from
/// « Repos », then every minute, aligned on the start of the session, for the duration. A finished rest that the session still keeps
/// (until the next set) no longer makes the banner redraw every second.
struct ResumeSessionSchedule: TimelineSchedule {
    let session: LiveSession

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        Entries(upcoming: startDate, session: session)
    }

    struct Entries: Sequence, IteratorProtocol {
        fileprivate var upcoming: Date?
        fileprivate let session: LiveSession

        mutating func next() -> Date? {
            guard let current = upcoming else { return nil }
            upcoming = ResumeSessionSchedule.tick(after: current, session: session)
            return current
        }
    }

    /// The moment of the next redraw, strictly after `date`.
    static func tick(after date: Date, session: LiveSession) -> Date {
        if let rest = session.rest, date < rest.endsAt {
            return min(rest.endsAt, aligned(after: date, anchor: rest.startedAt, step: 1))
        }
        return aligned(after: date, anchor: session.startedAt, step: 60)
    }

    /// The first `anchor + n × step` after `date`.
    private static func aligned(after date: Date, anchor: Date, step: TimeInterval) -> Date {
        let elapsed = date.timeIntervalSince(anchor)
        let steps = (elapsed / step).rounded(.down) + 1
        return anchor.addingTimeInterval(max(1, steps) * step)
    }
}
