package fr.seonay.pulse.engine.scoring

import kotlin.math.max

/** Resting heart rate score by gap from the 7-day mean (requirements §4.3, Swift `RHRScorer`). */
object RhrScorer {
    fun score(
        todayBpm: Double,
        baselineMeanBpm: Double,
    ): Double {
        val delta = todayBpm - baselineMeanBpm
        return when {
            delta <= 0 -> 100.0
            delta <= 7 -> 100 - delta * 8.5
            else -> max(0.0, 40 - (delta - 7) * 10)
        }
    }
}
