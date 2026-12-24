import Foundation

/// The split of the week that onboarding derives from the profile: `sessions` sessions per week, of which `runs` are
/// runs; the rest, `strength`, is strength.
public struct WeekSplit: Sendable, Equatable {
    /// The sessions per week chosen: the adopted week has no more, unless the template alone already has more.
    public var sessions: Int
    /// The runs the slider asks for, never more than `sessions`.
    public var runs: Int

    /// The strength sessions the week asks for: those the runs do not take.
    public var strength: Int {
        sessions - runs
    }

    public init(sessions: Int, runs: Int) {
        self.sessions = max(0, sessions)
        self.runs = min(max(0, runs), self.sessions)
    }

    /// The slider's split: `round(jours × (1 − focus))` strength sessions, the rest in runs.
    public init(focus: Double, daysPerWeek: Int) {
        self.init(sessions: daysPerWeek, runs: RunDayPlanner.requestedRuns(focus: focus, daysPerWeek: daysPerWeek))
    }
}
