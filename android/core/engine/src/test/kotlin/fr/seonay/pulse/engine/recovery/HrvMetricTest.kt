package fr.seonay.pulse.engine.recovery

import fr.seonay.pulse.engine.domain.CalibrationState
import fr.seonay.pulse.engine.domain.Factor
import fr.seonay.pulse.engine.domain.HrvMetric
import fr.seonay.pulse.engine.domain.NightSample
import fr.seonay.pulse.engine.domain.SleepSummary
import java.time.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertTrue

/** A baseline never mixes SDNN (Apple Health) and RMSSD (Health Connect): spec §6.3. */
class HrvMetricTest {
    private val day = LocalDate.of(2026, 11, 20)

    private fun history(metric: HrvMetric) =
        (1..14).map {
            NightSample(
                day = day.minusDays(it.toLong()),
                hrvMs = if (it % 2 == 0) 49.0 else 51.0,
                hrvMetric = metric,
                restingHeartRate = 50.0,
                sleep = SleepSummary(450, 90),
            )
        }

    private val today =
        NightSample(day = day, hrvMs = 50.0, hrvMetric = HrvMetric.RMSSD, restingHeartRate = 50.0, sleep = SleepSummary(450, 90))

    @Test
    fun baselineNeverMixesMetrics() {
        val outcome = RecoveryCalculator().compute(day, today, history(HrvMetric.SDNN))
        val result = assertIs<RecoveryOutcome.Measured>(outcome).result
        assertTrue(Factor.HRV in result.missing)
    }

    /** A night without HRV has no metric of its own: calibration follows the history's metric, not the default. */
    @Test
    fun aNightWithoutHrvKeepsTheCalibrationOfTheHistoryMetric() {
        val withoutHrv = NightSample(day = day, restingHeartRate = 50.0, sleep = SleepSummary(450, 90))
        val outcome = RecoveryCalculator().compute(day, withoutHrv, history(HrvMetric.RMSSD))
        val result = assertIs<RecoveryOutcome.Measured>(outcome).result
        assertEquals(CalibrationState.Ready, result.calibration)
        assertEquals(14, result.insight.hrvBaselineNights)
    }

    @Test
    fun sameMetricKeepsTheHrvFactor() {
        val outcome = RecoveryCalculator().compute(day, today, history(HrvMetric.RMSSD))
        val result = assertIs<RecoveryOutcome.Measured>(outcome).result
        assertTrue(result.factors.any { it.factor == Factor.HRV })
    }
}
