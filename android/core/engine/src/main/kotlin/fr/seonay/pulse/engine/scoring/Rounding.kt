package fr.seonay.pulse.engine.scoring

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.sign

/**
 * Rounds to the nearest integer, a half away from zero, like Swift's `Double.rounded()`. Kotlin's `round` rounds a half
 * to even (30.5 gives 30): every rounding that mirrors the Swift engine goes through here.
 */
internal fun roundHalfAwayFromZero(x: Double): Double = sign(x) * floor(abs(x) + 0.5)
