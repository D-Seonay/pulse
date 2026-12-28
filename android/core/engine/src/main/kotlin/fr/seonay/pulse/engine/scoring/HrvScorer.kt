package fr.seonay.pulse.engine.scoring

import kotlin.math.max

/** HRV score by z-score tiers (requirements §4.2, Swift `HRVScorer`). */
object HrvScorer {
    fun score(zScore: Double): Double =
        when {
            zScore >= 0.5 -> 100.0
            zScore >= -0.5 -> 80 + (zScore + 0.5) * 20
            zScore >= -1.5 -> 50 + (zScore + 1.5) * 30
            else -> max(10.0, 50 + (zScore + 1.5) * 25)
        }
}
