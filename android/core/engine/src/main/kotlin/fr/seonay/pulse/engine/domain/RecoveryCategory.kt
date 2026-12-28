package fr.seonay.pulse.engine.domain

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** The category of a recovery score (iOS spec §5.2). Serial names are the Swift raw values. */
@Serializable
enum class RecoveryCategory {
    @SerialName("optimal")
    OPTIMAL,

    @SerialName("normal")
    NORMAL,

    @SerialName("moderateFatigue")
    MODERATE_FATIGUE,

    @SerialName("overreached")
    OVERREACHED,
    ;

    /** The highest whole score of the category (64 for moderate fatigue); `null` for optimal, which goes up to 100. */
    val ceiling: Double?
        get() =
            when (this) {
                OVERREACHED -> 39.0
                MODERATE_FATIGUE -> 64.0
                NORMAL -> 89.0
                OPTIMAL -> null
            }

    companion object {
        /** Optimal from 90, normal from 65, moderate fatigue from 40, overreached below. */
        fun of(score: Double): RecoveryCategory =
            when {
                score >= 90 -> OPTIMAL
                score >= 65 -> NORMAL
                score >= 40 -> MODERATE_FATIGUE
                else -> OVERREACHED
            }
    }
}
