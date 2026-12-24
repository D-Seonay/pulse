import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Where the deload week stands (spec M6 §10).
public enum DeloadStatus: Sendable, Equatable {
    case none
    /// Accepted at `since`: started sessions are lightened until Sunday.
    case active(since: Date, until: Date)
    /// Declined: started sessions carry the declined deload until Sunday.
    case declined(until: Date)
    /// The planned deload week of a block (#247), from Monday `since` to Monday `until` (excluded): sessions are lightened as
    /// during an accepted deload, with no offer.
    case planned(since: Date, until: Date)
}

/// The offer of a deload week: the day's ratio, which has been above the threshold for two days.
public struct DeloadOffer: Sendable, Equatable {
    public var ratio: Double

    public init(ratio: Double) {
        self.ratio = ratio
    }
}

/// The deload week (spec M6 §10): offered when ACWR stays ≥ 1.5 two days in a row on a real training base, accepted or
/// declined until the following Sunday.
public enum Deload {
    public static let ratioThreshold = 1.5

    /// The end (excluded) of the window of a decision made at `decision`: the day after the following Sunday. On a Sunday, it is
    /// the Sunday after.
    public static func windowEnd(from decision: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: decision)
        let toSunday = Weekday.sunday.index - Weekday(date: day, calendar: calendar).index
        let days = (toSunday == 0 ? 7 : toSunday) + 1
        return calendar.date(byAdding: .day, value: days, to: day) ?? day
    }

    /// The most recent decision wins, while its window runs.
    public static func status(profile: UserProfile?, now: Date, calendar: Calendar) -> DeloadStatus {
        let accepted = profile?.deloadWeekStartedAt
        let declined = profile?.deloadDeclinedAt
        if let accepted, accepted >= (declined ?? .distantPast) {
            let end = windowEnd(from: accepted, calendar: calendar)
            return now >= accepted && now < end ? .active(since: accepted, until: end) : .none
        }
        if let declined {
            let end = windowEnd(from: declined, calendar: calendar)
            return now >= declined && now < end ? .declined(until: end) : .none
        }
        return .none
    }

    /// The deload to offer: ratio ≥ 1.5 today and yesterday, with 28 days of history, no decision in progress.
    /// `historyStart` comes from `TrainingLoad.historyStart`, read over the whole history. Without three sessions in the two
    /// weeks before the acute week, the high ratio is that of a return after a break: nothing is offered. `extra`: the load of
    /// the other Apple Health workouts (`HealthActivities`).
    /// During the planned deload week of a block (`block`), nothing is offered: the deload is already happening.
    public static func offer(sessions: [WorkoutSession], extra: [LoadSession] = [], historyStart: Date?, profile: UserProfile?,
                             block: TrainingBlock? = nil, now: Date, calendar: Calendar) -> DeloadOffer? {
        guard let profile, status(profile: profile, block: block, now: now, calendar: calendar) == .none,
              let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else { return nil }
        let midnight = calendar.startOfDay(for: now)
        guard let today = TrainingLoad.acwr(sessions: sessions, extra: extra, historyStart: historyStart, now: now, calendar: calendar),
              today.ratio >= ratioThreshold,
              TrainingLoad.hasTrainingBase(sessions: sessions, extra: extra, now: now, calendar: calendar),
              let before = TrainingLoad.acwr(sessions: sessions.filter { $0.startedAt < midnight },
                                             extra: extra.filter { $0.date < midnight },
                                             historyStart: historyStart, now: yesterday, calendar: calendar),
              before.ratio >= ratioThreshold else { return nil }
        return DeloadOffer(ratio: today.ratio)
    }
}

extension DeloadStatus {
    /// True when sessions are lightened: accepted deload or planned deload week.
    public var isActive: Bool {
        switch self {
        case .active, .planned: true
        case .none, .declined: false
        }
    }
}
