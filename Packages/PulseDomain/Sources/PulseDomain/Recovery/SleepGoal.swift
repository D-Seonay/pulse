/// The sleep goal: the target duration each night, 8 hours by default, from 6 hours to 10 hours in 15 min steps.
/// A night is short when it stays more than an hour under the goal.
public enum SleepGoal {
    public static let defaultMinutes = 480
    public static let range = 360...600
    public static let stepMinutes = 15
    public static let shortNightMarginMinutes = 60
    /// Under 3 hours asleep, the night is called incomplete: almost always a watch taken off for part of the night (put back
    /// on the wrist at dawn, dead battery), not a night that was really that short. It is then treated as a night with no data:
    /// sleep factor absent, out of the debt. The threshold is the upper bound of the range in issue #197 (2 to 3 hours): better
    /// to discard a real 2 h 30 night, which HRV and resting heart rate still reflect, than to count as an all-nighter the
    /// 2 h 30 recorded from an 8 h night.
    public static let minimumNightMinutes = 180

    /// The profile goal clamped into `range`, `defaultMinutes` without a profile or without a value.
    public static func minutes(of profile: UserProfile?) -> Int {
        guard let minutes = profile?.sleepGoalMinutes else { return defaultMinutes }
        return min(max(minutes, range.lowerBound), range.upperBound)
    }

    /// Strictly more than an hour under the goal: exactly 7 h is not a short night at the default goal.
    public static func isShortNight(asleepMinutes: Int, goalMinutes: Int) -> Bool {
        asleepMinutes < goalMinutes - shortNightMarginMinutes
    }

    /// Strictly fewer than `minimumNightMinutes` asleep: exactly 3 h counts as a night, a short one.
    public static func isIncompleteNight(asleepMinutes: Int) -> Bool {
        asleepMinutes < minimumNightMinutes
    }
}
