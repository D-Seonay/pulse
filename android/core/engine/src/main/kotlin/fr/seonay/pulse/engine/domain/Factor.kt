package fr.seonay.pulse.engine.domain

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** A factor of the measured recovery score. Serial names are the Swift raw values (`Factor` in PulseDomain). */
@Serializable
enum class Factor {
    @SerialName("hrv")
    HRV,

    @SerialName("restingHeartRate")
    RESTING_HEART_RATE,

    @SerialName("sleep")
    SLEEP,
}
