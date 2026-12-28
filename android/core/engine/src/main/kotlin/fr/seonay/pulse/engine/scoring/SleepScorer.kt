package fr.seonay.pulse.engine.scoring

import fr.seonay.pulse.engine.domain.SleepGoal
import kotlin.math.min

/**
 * Sleep score: duration (70) and deep sleep share (30); duration alone (100) without stages (Swift `SleepScorer`).
 * Duration is measured against `targetMinutes`, the profile's sleep goal.
 */
object SleepScorer {
    private const val TARGET_DEEP_RATIO = 0.20

    fun score(
        asleepMinutes: Int,
        deepMinutes: Int?,
        targetMinutes: Int = SleepGoal.DEFAULT_MINUTES,
    ): Double {
        if (asleepMinutes <= 0) return 0.0
        val duration = min(1.0, asleepMinutes.toDouble() / targetMinutes.toDouble())
        if (deepMinutes == null) return duration * 100
        val deepRatio = deepMinutes.toDouble() / asleepMinutes.toDouble()
        return duration * 70 + min(1.0, deepRatio / TARGET_DEEP_RATIO) * 30
    }
}
