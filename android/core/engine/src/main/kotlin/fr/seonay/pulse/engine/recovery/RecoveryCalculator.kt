package fr.seonay.pulse.engine.recovery

import fr.seonay.pulse.engine.domain.CheckInAnswers
import fr.seonay.pulse.engine.domain.Factor
import fr.seonay.pulse.engine.domain.NightSample
import fr.seonay.pulse.engine.domain.RecoveryCategory
import fr.seonay.pulse.engine.domain.SleepGoal
import fr.seonay.pulse.engine.scoring.CheckInScorer
import fr.seonay.pulse.engine.scoring.FeelingAdjustment
import fr.seonay.pulse.engine.scoring.RecoveryScore
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * Computes a day's recovery score from that day's night and the previous nights (Swift `RecoveryCalculator`, without the
 * menstrual-cycle branches, which the Android app does not port). Days are calendar days (`LocalDate`), so a window that
 * spans a daylight-saving change still counts its nights by date.
 */
class RecoveryCalculator {
    /** `sleepGoalMinutes`: the profile's sleep goal. `checkIn`: the morning feeling, a slight modifier of a measured score. */
    fun compute(
        day: LocalDate,
        today: NightSample,
        history: List<NightSample>,
        sleepGoalMinutes: Int = SleepGoal.DEFAULT_MINUTES,
        checkIn: CheckInAnswers? = null,
    ): RecoveryOutcome {
        val hrv = hrvFactor(day, today, history)
        val restingHeartRate = restingHeartRateFactor(day, today, history)
        val sleep = sleepFactor(day, today, history, sleepGoalMinutes)
        val present = listOfNotNull(hrv.score, restingHeartRate?.score, sleep.score)

        val missing = Factor.entries.filter { factor -> present.none { it.factor == factor } }
        if (!isEnoughForScore(present.map { it.factor })) return RecoveryOutcome.NeedsCheckIn(missing)

        val totalWeight = present.fold(0.0) { total, partial -> total + nominalWeight(partial.factor) }
        val factors =
            present.map {
                FactorScore(it.factor, it.score, nominalWeight(it.factor) / totalWeight, it.todayValue, it.baselineValue)
            }
        val measured = weightedScore(present.map { it.factor to it.score })
        val feeling = checkIn?.let { FeelingAdjustment.apply(measured, CheckInScorer.score(it)) }
        val score = feeling?.score ?: measured
        val insight =
            RecoveryInsight(
                hrvBaselineNights = hrv.nights.used,
                hrvSetAsideNights = hrv.nights.setAside,
                restingHeartRateSource = restingHeartRate?.source,
                sleepDebtMinutes = sleep.debtMinutes,
            )
        return RecoveryOutcome.Measured(
            RecoveryResult(day, score, RecoveryCategory.of(score), factors, missing, hrv.calibration, insight, feeling),
        )
    }

    /** Number of calendar days from the night to the computed day. */
    internal fun offset(
        night: NightSample,
        day: LocalDate,
    ): Long = ChronoUnit.DAYS.between(night.day, day)

    /** The nights of the `days` calendar days before `day`, the day itself excluded. */
    internal fun nights(
        history: List<NightSample>,
        day: LocalDate,
        days: Int,
    ): List<NightSample> = history.filter { offset(it, day) in 1..days.toLong() }

    companion object {
        /** The window of the HRV baseline, in days before the computed day. */
        const val HRV_WINDOW_DAYS = 14

        /** The window in which calibration is counted: wider than the baseline. */
        const val CALIBRATION_WINDOW_DAYS = 28

        /** The number of valid nights the calibration window needs for the baseline to be called ready. */
        const val CALIBRATION_NIGHTS = 14
        const val RESTING_HEART_RATE_WINDOW_DAYS = 7
        const val RESTING_HEART_RATE_MINIMUM_VALUES = 3

        /** Below this number of present factors, the score gives way to the check-in, except sleep alone. */
        const val MINIMUM_FACTORS = 2

        /** Nominal weights: HRV 0.50 / resting heart rate 0.25 / sleep 0.25. */
        fun nominalWeight(factor: Factor): Double =
            when (factor) {
                Factor.HRV -> 0.50
                Factor.RESTING_HEART_RATE -> 0.25
                Factor.SLEEP -> 0.25
            }

        /** At least two factors, or sleep alone: HRV or resting heart rate alone are not enough. */
        fun isEnoughForScore(present: List<Factor>): Boolean = present.size >= MINIMUM_FACTORS || present == listOf(Factor.SLEEP)

        /** The weighted score of the present sub-scores, weights renormalized over them, rounded to an integer. */
        fun weightedScore(scores: List<Pair<Factor, Double>>): Double {
            val total = scores.fold(0.0) { sum, (factor, _) -> sum + nominalWeight(factor) }
            if (total <= 0) return 0.0
            return RecoveryScore.rounded(scores.fold(0.0) { sum, (factor, score) -> sum + score * nominalWeight(factor) / total })
        }
    }
}
