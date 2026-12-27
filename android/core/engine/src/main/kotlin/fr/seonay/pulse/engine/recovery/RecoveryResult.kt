package fr.seonay.pulse.engine.recovery

import fr.seonay.pulse.engine.domain.CalibrationState
import fr.seonay.pulse.engine.domain.Factor
import fr.seonay.pulse.engine.domain.RecoveryCategory
import fr.seonay.pulse.engine.domain.RestingHeartRateSource
import fr.seonay.pulse.engine.scoring.FeelingAdjustment
import java.time.LocalDate

/** A factor's contribution to the day's score; `weight` is renormalized over the present factors. */
data class FactorScore(
    val factor: Factor,
    val score: Double,
    val weight: Double,
    val todayValue: Double,
    val baselineValue: Double?,
)

/** What the calculation says about itself, for the « Pourquoi » screen. */
data class RecoveryInsight(
    /** The nights the HRV baseline rests on (0 without a baseline). */
    val hrvBaselineNights: Int,
    /** The nights in the window set aside for lack of enough HRV samples. */
    val hrvSetAsideNights: Int,
    /** Where the day's resting heart rate comes from; `null` when it does not count or its source is unknown. */
    val restingHeartRateSource: RestingHeartRateSource?,
    /** The 7-night sleep debt, in minutes; `null` without sleep last night. */
    val sleepDebtMinutes: Int?,
)

/** A day's measured recovery score with its breakdown. Factors and missing factors are in the order hrv, RHR, sleep. */
data class RecoveryResult(
    val day: LocalDate,
    val score: Double,
    val category: RecoveryCategory,
    val factors: List<FactorScore>,
    val missing: List<Factor>,
    val calibration: CalibrationState,
    val insight: RecoveryInsight,
    /** The morning feeling and what it changed; `null` without a check-in. `score` is then `feeling.score`. */
    val feeling: FeelingAdjustment.Result?,
)

/** A measured score, or a check-in to ask for when too many factors are missing. */
sealed interface RecoveryOutcome {
    data class Measured(
        val result: RecoveryResult,
    ) : RecoveryOutcome

    data class NeedsCheckIn(
        val missing: List<Factor>,
    ) : RecoveryOutcome
}
