package fr.seonay.pulse.engine.scoring

/**
 * The recovery score is a whole number from 0 to 100, rounded once in the engine before its category is read (Swift
 * `RecoveryScore`). Factor sub-scores keep their decimals.
 */
object RecoveryScore {
    /** Rounding to nearest, a half up (64.5 gives 65), bounded to 0…100. */
    fun rounded(raw: Double): Double = roundHalfAwayFromZero(raw).coerceIn(0.0, 100.0)
}
