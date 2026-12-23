import Foundation
import PulseDomain

/// Computes a day's recovery score from that day's night and the previous nights (spec §6.2, §6.3).
public struct RecoveryCalculator: Sendable {
    /// The window of the HRV baseline (median and MAD), in days before the computed day.
    public static let hrvWindowDays = 14
    /// The window in which calibration is counted: wider than the baseline, so that a night without a watch in the
    /// past two weeks does not restart calibration.
    public static let calibrationWindowDays = 28
    /// The number of valid nights the calibration window needs for the baseline to be called ready.
    public static let calibrationNights = 14
    public static let restingHeartRateWindowDays = 7
    public static let restingHeartRateMinimumValues = 3
    /// Nominal weights: HRV 0.50 / resting heart rate 0.25 / sleep 0.25 (spec §6.2).
    public static func nominalWeight(for factor: Factor) -> Double {
        switch factor {
        case .hrv: 0.50
        case .restingHeartRate: 0.25
        case .sleep: 0.25
        }
    }
    /// Below this number of present factors, the score gives way to the check-in, except sleep alone
    /// (`isEnoughForScore`).
    public static let minimumFactors = 2

    /// True when the present factors are enough for a measured score: at least two, or sleep alone. A night recorded
    /// without HRV or resting heart rate (iPhone without a watch, sleep app, new watch) gives a score from sleep rather than a
    /// check-in: the night is there, the Sleep screen shows it. HRV or resting heart rate alone are not enough.
    public static func isEnoughForScore(_ present: [Factor]) -> Bool {
        present.count >= minimumFactors || present == [.sleep]
    }

    let calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    /// `sleepGoalMinutes`: the profile's sleep goal, against which the sleep factor measures duration and debt.
    /// `checkIn`: how the user feels in the morning, which adds a slight modifier to the measured score (`FeelingAdjustment`).
    /// `cycle`: the cycle phase and the previous luteal phases (#243), when the setting is on; `nil` otherwise.
    public func compute(day: Date, today: NightSample, history: [NightSample],
                        sleepGoalMinutes: Int = SleepGoal.defaultMinutes, checkIn: CheckInAnswers? = nil,
                        cycle: CycleContext? = nil) -> RecoveryOutcome {
        let hrv = hrvFactor(day: day, today: today, history: history, cycle: cycle)
        let restingHeartRate = restingHeartRateFactor(day: day, today: today, history: history, cycle: cycle)
        let sleep = sleepFactor(day: day, today: today, history: history, goalMinutes: sleepGoalMinutes)
        let present = [hrv.score, restingHeartRate?.score, sleep.score].compactMap { $0 }

        let missing = Factor.allCases.filter { factor in !present.contains { $0.factor == factor } }
        guard Self.isEnoughForScore(present.map(\.factor)) else {
            return .needsCheckIn(missing: missing)
        }

        let totalWeight = present.reduce(0) { $0 + Self.nominalWeight(for: $1.factor) }
        let factors = present.map { partial in
            FactorScore(factor: partial.factor, score: partial.score,
                        weight: Self.nominalWeight(for: partial.factor) / totalWeight,
                        todayValue: partial.todayValue, baselineValue: partial.baselineValue)
        }
        let measured = Self.weightedScore(present.map { ($0.factor, $0.score) })
        let feeling = checkIn.map { FeelingAdjustment.apply(measured: measured, checkInScore: CheckInScorer.score($0)) }
        // `measured` and the feeling are already whole points (`RecoveryScore`): the category is read from the displayed number.
        let score = feeling?.score ?? measured
        let insight = RecoveryInsight(hrvBaselineNights: hrv.nights.used, hrvSetAsideNights: hrv.nights.setAside,
                                      restingHeartRateSource: restingHeartRate?.source,
                                      sleepDebtMinutes: sleep.debtMinutes,
                                      cycle: Self.cycleInsight(cycle, hrv: hrv.nights, restingHeartRate: restingHeartRate))
        return .measured(RecoveryResult(day: day, score: score, category: RecoveryCategory(score: score),
                                        factors: factors, missing: missing, calibration: hrv.calibration,
                                        insight: insight, feeling: feeling))
    }

    /// What the « Pourquoi » screen says about the calculation (baseline nights, source of the resting heart rate, sleep debt),
    /// even when the score itself is frozen or saved.
    public func insight(day: Date, today: NightSample, history: [NightSample],
                        sleepGoalMinutes: Int = SleepGoal.defaultMinutes, cycle: CycleContext? = nil) -> RecoveryInsight {
        let nights = hrvSelection(day: day, history: history, cycle: cycle)
        let restingHeartRate = restingHeartRateFactor(day: day, today: today, history: history, cycle: cycle)
        return RecoveryInsight(hrvBaselineNights: nights.used, hrvSetAsideNights: nights.setAside,
                               restingHeartRateSource: restingHeartRate?.source,
                               sleepDebtMinutes: sleepFactor(day: day, today: today, history: history,
                                                             goalMinutes: sleepGoalMinutes).debtMinutes,
                               cycle: Self.cycleInsight(cycle, hrv: nights, restingHeartRate: restingHeartRate))
    }

    /// The weighted score of the present sub-scores: nominal weights renormalized over them, rounded to an integer (`RecoveryScore`):
    /// this is where, and only where, the measured score is rounded. The same calculation rereads a saved score.
    public static func weightedScore(_ scores: [(factor: Factor, score: Double)]) -> Double {
        let total = scores.reduce(0) { $0 + nominalWeight(for: $1.factor) }
        guard total > 0 else { return 0 }
        return RecoveryScore.rounded(scores.reduce(0) { $0 + $1.score * nominalWeight(for: $1.factor) / total })
    }

    /// Number of calendar days between the night and the computed day.
    func offset(from night: NightSample, to day: Date) -> Int? {
        calendar.dateComponents([.day], from: night.day, to: day).day
    }

    /// The nights of the `days` calendar days before `day`, the day itself excluded.
    func nights(of history: [NightSample], before day: Date, days: Int) -> [NightSample] {
        history.filter { offset(from: $0, to: day).map { (1...days).contains($0) } ?? false }
    }
}

/// What the calculation says about itself, for the « Pourquoi » screen. Recomputed on the fly, never saved.
public struct RecoveryInsight: Sendable, Equatable {
    /// The nights the HRV baseline rests on (0 without a baseline).
    public var hrvBaselineNights: Int
    /// The nights in the window set aside for lack of enough SDNN samples (`HRVBaseline.minimumSamplesPerNight`).
    public var hrvSetAsideNights: Int
    /// Where the day's resting heart rate comes from; `nil` when it does not count, or when its source is unknown.
    public var restingHeartRateSource: RestingHeartRateSource?
    /// The 7-night sleep debt, in minutes; `nil` without sleep last night.
    public var sleepDebtMinutes: Int?
    /// The cycle phase and what it changed in the calculation (#243); `nil` when the cycle is not taken into account.
    public var cycle: CycleInsight?

    public init(hrvBaselineNights: Int, hrvSetAsideNights: Int, restingHeartRateSource: RestingHeartRateSource?,
                sleepDebtMinutes: Int?, cycle: CycleInsight? = nil) {
        self.hrvBaselineNights = hrvBaselineNights
        self.hrvSetAsideNights = hrvSetAsideNights
        self.restingHeartRateSource = restingHeartRateSource
        self.sleepDebtMinutes = sleepDebtMinutes
        self.cycle = cycle
    }
}
