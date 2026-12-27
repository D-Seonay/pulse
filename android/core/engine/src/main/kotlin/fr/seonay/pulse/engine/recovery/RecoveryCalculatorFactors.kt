package fr.seonay.pulse.engine.recovery

import fr.seonay.pulse.engine.domain.CalibrationState
import fr.seonay.pulse.engine.domain.Factor
import fr.seonay.pulse.engine.domain.NightSample
import fr.seonay.pulse.engine.domain.RestingHeartRateSource
import fr.seonay.pulse.engine.domain.SleepGoal
import fr.seonay.pulse.engine.scoring.HrvBaseline
import fr.seonay.pulse.engine.scoring.HrvScorer
import fr.seonay.pulse.engine.scoring.RhrScorer
import fr.seonay.pulse.engine.scoring.SleepDebt
import fr.seonay.pulse.engine.scoring.SleepScorer
import java.time.LocalDate

internal class PartialFactor(
    val factor: Factor,
    val score: Double,
    val todayValue: Double,
    val baselineValue: Double?,
)

/** The nights of the HRV baseline: the values kept, and the nights set aside for lack of enough samples. */
internal class HrvNights(
    val values: List<Double>,
    val setAside: Int,
) {
    val used: Int get() = if (values.size >= HrvBaseline.MINIMUM_NIGHTS) values.size else 0
}

internal class HrvFactor(
    val score: PartialFactor?,
    val calibration: CalibrationState,
    val nights: HrvNights,
)

internal class RestingHeartRateFactor(
    val score: PartialFactor,
    val source: RestingHeartRateSource?,
)

internal class SleepFactor(
    val score: PartialFactor?,
    val debtMinutes: Int?,
)

/**
 * The HRV factor (absent without a baseline or without a valid value today), the calibration state and the baseline
 * nights. The baseline comes from the valid nights of the 14 days before; calibration from those of the 28 days before,
 * ready from 14. Only nights measured with today's metric count: a baseline never mixes SDNN and RMSSD (spec §6.3). A
 * night without HRV has no metric of its own: it follows the latest night of the history that has one.
 */
internal fun RecoveryCalculator.hrvFactor(
    day: LocalDate,
    today: NightSample,
    history: List<NightSample>,
): HrvFactor {
    val metric =
        if (today.hrvMs != null) {
            today.hrvMetric
        } else {
            history.filter { it.hrvMs != null && it.day < day }.maxByOrNull { it.day }?.hrvMetric ?: today.hrvMetric
        }
    val sameMetric = history.filter { it.hrvMetric == metric }
    val selection = hrvNights(day, sameMetric)
    val calibrationNights = validHrv(nights(sameMetric, day, RecoveryCalculator.CALIBRATION_WINDOW_DAYS)).size
    val calibration =
        if (calibrationNights < RecoveryCalculator.CALIBRATION_NIGHTS) {
            CalibrationState.Calibrating(calibrationNights)
        } else {
            CalibrationState.Ready
        }
    val baseline = HrvBaseline.from(selection.values, metric)
    val value = today.hrvMs
    if (baseline == null || value == null || !HrvBaseline.isValid(value, today.hrvMetric)) {
        return HrvFactor(null, calibration, selection)
    }
    val factor = PartialFactor(Factor.HRV, HrvScorer.score(baseline.zScore(value)), value, baseline.typicalMs)
    return HrvFactor(factor, calibration, selection)
}

/**
 * The valid nights of the 14 days before, without those with fewer than `HrvBaseline.MINIMUM_SAMPLES_PER_NIGHT` samples.
 * If not enough nights remain for a baseline, all valid nights are used and none is set aside.
 */
internal fun RecoveryCalculator.hrvNights(
    day: LocalDate,
    history: List<NightSample>,
): HrvNights {
    val window =
        nights(history, day, RecoveryCalculator.HRV_WINDOW_DAYS).filter { night ->
            night.hrvMs?.let { HrvBaseline.isValid(it, night.hrvMetric) } == true
        }
    val wellSampled = window.filter { HrvBaseline.isWellSampled(it.hrvSampleCount) }
    if (wellSampled.size < HrvBaseline.MINIMUM_NIGHTS) return HrvNights(validHrv(window), setAside = 0)
    return HrvNights(validHrv(wellSampled), setAside = window.size - wellSampled.size)
}

private fun validHrv(nights: List<NightSample>): List<Double> =
    nights.mapNotNull { night -> night.hrvMs?.takeIf { HrvBaseline.isValid(it, night.hrvMetric) } }

/**
 * The reference is the mean of the 7 days before, read from the same source as the day's value. A « lowest of the night »
 * value without enough nights of that source is compared by its Apple sample; without
 * `RESTING_HEART_RATE_MINIMUM_VALUES` comparable values, no factor.
 */
internal fun RecoveryCalculator.restingHeartRateFactor(
    day: LocalDate,
    today: NightSample,
    history: List<NightSample>,
): RestingHeartRateFactor? {
    val window = nights(history, day, RecoveryCalculator.RESTING_HEART_RATE_WINDOW_DAYS)
    val sources = mutableListOf(today.restingHeartRateSource)
    if (today.restingHeartRateSource == RestingHeartRateSource.OVERNIGHT_LOWEST) sources += RestingHeartRateSource.APPLE_NEAR_WAKE
    for (source in sources) {
        val bpm = restingHeartRate(today, source) ?: continue
        val reference = window.mapNotNull { restingHeartRate(it, source) }
        if (reference.size < RecoveryCalculator.RESTING_HEART_RATE_MINIMUM_VALUES) continue
        val mean = reference.fold(0.0) { sum, value -> sum + value } / reference.size
        val factor = PartialFactor(Factor.RESTING_HEART_RATE, RhrScorer.score(bpm, mean), bpm, mean)
        return RestingHeartRateFactor(factor, source)
    }
    return null
}

/** The night's resting heart rate read at `source`; without a source, that of nights without a source. */
internal fun restingHeartRate(
    night: NightSample,
    source: RestingHeartRateSource?,
): Double? =
    when (source) {
        RestingHeartRateSource.OVERNIGHT_LOWEST ->
            night.restingHeartRate.takeIf { night.restingHeartRateSource == RestingHeartRateSource.OVERNIGHT_LOWEST }
        RestingHeartRateSource.APPLE_NEAR_WAKE ->
            night.appleRestingHeartRate
                ?: night.restingHeartRate.takeIf { night.restingHeartRateSource == RestingHeartRateSource.APPLE_NEAR_WAKE }
        null -> night.restingHeartRate.takeIf { night.restingHeartRateSource == null }
    }

/**
 * 70% the last night, 30% the 7-night debt, the last one included. An incomplete last night (under 3 h recorded) counts
 * as a night without data: no factor, no debt.
 */
internal fun RecoveryCalculator.sleepFactor(
    day: LocalDate,
    today: NightSample,
    history: List<NightSample>,
    goalMinutes: Int,
): SleepFactor {
    val sleep = today.sleep
    if (sleep == null || SleepGoal.isIncompleteNight(sleep.asleepMinutes)) return SleepFactor(null, null)
    val lastNight = SleepScorer.score(sleep.asleepMinutes, sleep.deepMinutes, goalMinutes)
    val previous =
        nights(history, day, SleepDebt.WINDOW_NIGHTS - 1).mapNotNull { night ->
            night.sleep?.let { SleepDebt.Night(offset(night, day).toInt(), it.asleepMinutes) }
        }
    val debt = SleepDebt.minutes(listOf(SleepDebt.Night(0, sleep.asleepMinutes)) + previous, goalMinutes)
    val score = SleepDebt.sleepFactor(lastNight, SleepDebt.score(debt, goalMinutes))
    return SleepFactor(PartialFactor(Factor.SLEEP, score, sleep.asleepMinutes.toDouble(), null), debt)
}
