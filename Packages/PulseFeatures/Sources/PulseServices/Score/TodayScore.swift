import PulseDomain

/// What the Today screen shows: yesterday before 04:00, a score, or the check-in to do.
public enum TodayScore: Sendable, Equatable {
    /// Before 04:00, the day has not started: yesterday's score is kept, if it exists.
    case beforeDayStart(yesterday: DailyRecovery?)
    case scored(DailyRecovery)
    /// The data is not enough; `missing` lists the absent factors.
    case needsCheckIn(missing: [Factor])
}

public enum DailyScoreError: Error, Equatable {
    /// The score of the day is frozen: it no longer accepts a check-in.
    case frozen
    /// No score today: there is no adjusted session to keep or leave.
    case noScoreToday
}
