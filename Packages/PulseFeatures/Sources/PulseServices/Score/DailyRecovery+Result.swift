import Foundation
import PulseDomain
import PulseRecoveryEngine

extension DailyRecovery {
    /// A measured score: sub-scores, day values and baselines come from the computation's factors, sleep duration from the night.
    init(result: RecoveryResult, night: NightSample, now: Date) {
        func factor(_ factor: Factor) -> FactorScore? {
            result.factors.first { $0.factor == factor }
        }
        let hrv = factor(.hrv)
        let restingHeartRate = factor(.restingHeartRate)
        self.init(day: result.day, score: result.score, category: result.category, isEstimated: false,
                  hrvScore: hrv?.score, restingHeartRateScore: restingHeartRate?.score, sleepScore: factor(.sleep)?.score,
                  sdnnMs: hrv?.todayValue, sdnnBaselineMs: hrv?.baselineValue,
                  restingHeartRate: restingHeartRate?.todayValue, restingHeartRateBaseline: restingHeartRate?.baselineValue,
                  asleepMinutes: night.sleep?.asleepMinutes, deepMinutes: night.sleep?.deepMinutes,
                  coreMinutes: night.sleep?.coreMinutes, remMinutes: night.sleep?.remMinutes,
                  unspecifiedMinutes: night.sleep?.unspecifiedMinutes, awakeMinutes: night.sleep?.awakeMinutes,
                  missingFactors: result.missing, calibration: result.calibration, adjustments: [],
                  createdAt: now, updatedAt: now)
    }
}
