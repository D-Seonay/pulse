package fr.seonay.pulse.engine.domain

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.LocalDate

/** How the night's heart-rate variability was measured. Apple Health gives SDNN, Health Connect gives RMSSD. */
enum class HrvMetric { SDNN, RMSSD }

/** Where a night's resting heart rate comes from. Serial names are the Swift raw values. */
@Serializable
enum class RestingHeartRateSource {
    /** The lowest heart rate of the night. */
    @SerialName("overnightLowest")
    OVERNIGHT_LOWEST,

    /** The resting heart rate Apple Health records near waking up. */
    @SerialName("appleNearWake")
    APPLE_NEAR_WAKE,
}

/** A night's sleep: minutes asleep and, when the source gives stages, minutes of deep sleep. */
data class SleepSummary(
    val asleepMinutes: Int,
    val deepMinutes: Int? = null,
)

/**
 * What the engine knows of one night, dated by the day it ends on. `hrvMs` is measured with `hrvMetric`; a baseline
 * never mixes two metrics.
 */
data class NightSample(
    val day: LocalDate,
    val hrvMs: Double? = null,
    val hrvMetric: HrvMetric = HrvMetric.SDNN,
    val hrvSampleCount: Int? = null,
    val restingHeartRate: Double? = null,
    val restingHeartRateSource: RestingHeartRateSource? = null,
    val appleRestingHeartRate: Double? = null,
    val sleep: SleepSummary? = null,
)
