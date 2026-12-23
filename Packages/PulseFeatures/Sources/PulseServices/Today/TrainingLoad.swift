import Foundation
import PulseDomain
import PulseRecoveryEngine

/// The training load drawn from the recorded sessions: what feeds the acute / chronic ratio.
public enum TrainingLoad {
    /// The RPE of a session with no recorded or estimated effort.
    static let defaultRPE = 6.0
    /// Cycling weighs less on the body than its duration suggests: its counted RPE does not go above this cap.
    static let rideRPECap = 5.0

    /// The start of the training history: the end of onboarding or the oldest recorded session, whichever is older. `sessions` is
    /// the whole history, never a slice: the Today tab, Stats, the recap and the widgets thus start from the same day and show
    /// the same ratio. A run or ride imported from Apple Health does not push this start back: those outings predate Pulse, and
    /// a new user's chronic load would rest on them alone (a Hevy import, on the other hand, brings strength sessions and
    /// counts).
    public static func historyStart(sessions: [WorkoutSession], onboardingCompletedAt: Date?) -> Date? {
        let oldestRecorded = sessions.lazy.filter { $0.source != .appleHealth }.map(\.startedAt).min()
        return historyStart(oldestRecorded: oldestRecorded, onboardingCompletedAt: onboardingCompletedAt)
    }

    /// The same start, for whoever reads the oldest recorded session from the repository (`WorkoutRepository.oldestRecordedStart`)
    /// without loading the history.
    public static func historyStart(oldestRecorded: Date?, onboardingCompletedAt: Date?) -> Date? {
        [onboardingCompletedAt, oldestRecorded].compactMap { $0 }.min()
    }

    /// Finished and abandoned sessions count (spec M4 §14.6), never a session still in progress. `historyStart` comes from
    /// `historyStart(sessions:onboardingCompletedAt:)`, read over the whole history; `sessions` may be only the last 28 days.
    /// Under 28 days of history, with no history start or no load, there is no ratio.
    /// `extra`: the load of the other Apple Health workouts (`HealthActivities`), which are not sessions.
    public static func acwr(sessions: [WorkoutSession], extra: [LoadSession] = [], historyStart: Date?, now: Date,
                            calendar: Calendar) -> ACWRResult? {
        guard let historyStart else { return nil }
        return LoadCalculator(calendar: calendar).acwr(sessions: counted(sessions) + extra, asOf: now, historyStart: historyStart)
    }

    /// True if the two weeks before the acute week carry enough sessions for a high ratio to mean overload
    /// (`LoadCalculator.hasTrainingBase`): without this base, it is a return after a break.
    public static func hasTrainingBase(sessions: [WorkoutSession], extra: [LoadSession] = [], now: Date, calendar: Calendar) -> Bool {
        LoadCalculator(calendar: calendar).hasTrainingBase(sessions: counted(sessions) + extra, asOf: now)
    }

    /// The sessions that count in the load, with their load.
    private static func counted(_ sessions: [WorkoutSession]) -> [LoadSession] {
        sessions.filter { $0.status == .completed || $0.status == .abandoned }.compactMap(loadSession)
    }

    static func loadSession(_ session: WorkoutSession) -> LoadSession? {
        guard let minutes = minutes(of: session), minutes > 0 else { return nil }
        let rpe = session.overallRPE ?? session.estimatedRPE ?? defaultRPE
        return LoadSession(date: session.startedAt, minutes: minutes, rpe: session.kind == .ride ? min(rpe, rideRPECap) : rpe)
    }

    private static func minutes(of session: WorkoutSession) -> Double? {
        if let duration = session.durationMinutes { return duration }
        return session.endedAt.map { $0.timeIntervalSince(session.startedAt) / 60 }
    }
}
