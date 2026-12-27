package fr.seonay.pulse.engine.cases

import fr.seonay.pulse.engine.domain.CheckInAnswers
import fr.seonay.pulse.engine.domain.Factor
import fr.seonay.pulse.engine.domain.HrvMetric
import fr.seonay.pulse.engine.domain.NightSample
import fr.seonay.pulse.engine.domain.RecoveryCategory
import fr.seonay.pulse.engine.domain.RestingHeartRateSource
import fr.seonay.pulse.engine.domain.SleepSummary
import kotlinx.serialization.Serializable
import java.time.LocalDate

/** A case file of `recovery/`: a whole day through the calculator, as the Swift engine computed it. */
@Serializable
data class RecoveryCase(
    val name: String,
    val input: Input,
    val expected: Expected,
) {
    @Serializable
    data class Input(
        val day: String,
        val today: Night,
        val history: List<Night>,
        val sleepGoalMinutes: Int,
        val checkIn: CheckIn? = null,
    )

    /** Every key Swift's `NightSample` and `SleepSummary` can emit. */
    @Serializable
    data class Night(
        val day: String,
        val sdnnMs: Double? = null,
        val sdnnSampleCount: Int? = null,
        val restingHeartRate: Double? = null,
        val restingHeartRateSource: RestingHeartRateSource? = null,
        val appleRestingHeartRate: Double? = null,
        val sleep: Sleep? = null,
    ) {
        fun toDomain(): NightSample =
            NightSample(
                day = LocalDate.parse(day),
                hrvMs = sdnnMs,
                hrvMetric = HrvMetric.SDNN,
                hrvSampleCount = sdnnSampleCount,
                restingHeartRate = restingHeartRate,
                restingHeartRateSource = restingHeartRateSource,
                appleRestingHeartRate = appleRestingHeartRate,
                sleep = sleep?.let { SleepSummary(asleepMinutes = it.asleepMinutes, deepMinutes = it.deepMinutes) },
            )
    }

    @Serializable
    data class Sleep(
        val asleepMinutes: Int,
        val deepMinutes: Int? = null,
        val coreMinutes: Int? = null,
        val remMinutes: Int? = null,
        val unspecifiedMinutes: Int? = null,
        val awakeMinutes: Int? = null,
    )

    @Serializable
    data class CheckIn(
        val sleep: Int,
        val pain: Int,
        val motivation: Int,
    ) {
        fun toDomain(): CheckInAnswers = CheckInAnswers(sleep, pain, motivation)
    }

    @Serializable
    data class Expected(
        val outcome: String,
        val missing: List<Factor>,
        val score: Double? = null,
        val category: RecoveryCategory? = null,
        val calibration: String? = null,
        val factors: List<FactorCase>? = null,
        val feeling: Feeling? = null,
        val insight: Insight? = null,
    )

    @Serializable
    data class FactorCase(
        val factor: Factor,
        val score: Double,
        val weight: Double,
        val todayValue: Double,
        val baselineValue: Double? = null,
    )

    @Serializable
    data class Feeling(
        val measured: Double,
        val points: Double,
    )

    @Serializable
    data class Insight(
        val hrvBaselineNights: Int,
        val hrvSetAsideNights: Int,
        val restingHeartRateSource: RestingHeartRateSource? = null,
        val sleepDebtMinutes: Int? = null,
    )
}
