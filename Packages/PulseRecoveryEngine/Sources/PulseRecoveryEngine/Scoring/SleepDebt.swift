import PulseDomain

/// Sleep debt over 7 rolling nights, the last included: the weighted sum of the gaps to the profile's goal.
///
/// - Recent nights weigh more: the last counts in full, then each older night one seventh less (weight
///   `(7 − âge) / 7`, from 1 to 1/7). So the debt never exceeds the sum of the gaps: a single night one hour too short
///   makes one hour of debt, and 30 min less each night makes 2 h (30 × 4).
/// - A surplus repays only half (`surplusRepayment`).
/// - A night without data counts neither as debt nor as surplus; neither does an incomplete night (less than 3 h recorded,
///   `SleepGoal.isIncompleteNight`): it is a watch left on a table, not a short night.
/// - The debt is never negative: long nights do not put sleep « en réserve ».
public enum SleepDebt {
    /// The number of nights in the window, the last included.
    public static let windowNights = 7
    /// The share of a surplus that repays debt.
    public static let surplusRepayment = 0.5
    /// The share of the debt in the sleep factor; the last night keeps the rest (70%).
    public static let shareOfSleepFactor = 0.30

    /// A night in the window: its age in days (0 = this morning's night) and its minutes asleep.
    public struct Night: Sendable, Equatable {
        public var age: Int
        public var asleepMinutes: Int

        public init(age: Int, asleepMinutes: Int) {
            self.age = age
            self.asleepMinutes = asleepMinutes
        }
    }

    /// The debt in minutes, rounded; nights outside the window (negative age or ≥ 7) and incomplete nights are ignored.
    public static func minutes(nights: [Night], goalMinutes: Int) -> Int {
        let counted = nights.filter { (0..<windowNights).contains($0.age) && !SleepGoal.isIncompleteNight(asleepMinutes: $0.asleepMinutes) }
        let weighted = counted.reduce(0.0) { total, night in
            let gap = Double(goalMinutes - night.asleepMinutes)
            return total + weight(age: night.age) * (gap < 0 ? gap * surplusRepayment : gap)
        }
        return max(0, Int(weighted.rounded()))
    }

    /// The debt score, from 100 (no debt) to 0 (a whole night of goal behind, or more).
    public static func score(debtMinutes: Int, goalMinutes: Int) -> Double {
        guard goalMinutes > 0 else { return 100 }
        return max(0, 1 - Double(debtMinutes) / Double(goalMinutes)) * 100
    }

    /// The sleep factor: 70% last night (`SleepScorer`), 30% the debt.
    public static func sleepFactor(lastNightScore: Double, debtScore: Double) -> Double {
        lastNightScore * (1 - shareOfSleepFactor) + debtScore * shareOfSleepFactor
    }

    static func weight(age: Int) -> Double {
        Double(windowNights - age) / Double(windowNights)
    }
}
