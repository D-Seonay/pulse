import Foundation
import PulseServices
import SwiftUI

/// La cadence du bandeau « Reprendre la séance » (#291) : chaque seconde jusqu'à la fin du repos, pour l'anneau et la sortie de
/// « Repos », puis chaque minute, calée sur le début de la séance, pour la durée. Un repos fini que la séance garde encore
/// (jusqu'à la série suivante) ne fait plus redessiner le bandeau chaque seconde.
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

    /// Le moment du redessin suivant, strictement après `date`.
    static func tick(after date: Date, session: LiveSession) -> Date {
        if let rest = session.rest, date < rest.endsAt {
            return min(rest.endsAt, aligned(after: date, anchor: rest.startedAt, step: 1))
        }
        return aligned(after: date, anchor: session.startedAt, step: 60)
    }

    /// Le premier `anchor + n × step` après `date`.
    private static func aligned(after date: Date, anchor: Date, step: TimeInterval) -> Date {
        let elapsed = date.timeIntervalSince(anchor)
        let steps = (elapsed / step).rounded(.down) + 1
        return anchor.addingTimeInterval(max(1, steps) * step)
    }
}
