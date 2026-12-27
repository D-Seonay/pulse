package fr.seonay.pulse.engine.scoring

import fr.seonay.pulse.engine.domain.RecoveryCategory
import kotlin.math.max
import kotlin.math.min

/**
 * How the user feels in the morning when the score is measured: a slight modifier (Swift `FeelingAdjustment`). One tenth
 * of the gap between the check-in and the measured score, capped at ± [CAP] points, in whole points. It can lower the
 * category, never raise it: a better feeling raises the score at most to the top of its category.
 */
object FeelingAdjustment {
    const val CAP = 5.0
    private const val SHARE = 0.1

    /** The measured score and the points the feeling adds (or removes). */
    data class Result(
        val measured: Double,
        val points: Double,
    ) {
        val score: Double get() = measured + points
    }

    fun apply(
        measured: Double,
        checkInScore: Double,
    ): Result {
        val rounded = RecoveryScore.rounded(measured)
        val raw = min(CAP, max(-CAP, (checkInScore - rounded) * SHARE))
        var adjusted = RecoveryScore.rounded(rounded + raw)
        val ceiling = RecoveryCategory.of(rounded).ceiling
        if (adjusted > rounded && ceiling != null && adjusted > ceiling) {
            adjusted = max(rounded, ceiling)
        }
        return Result(measured = rounded, points = adjusted - rounded)
    }
}
