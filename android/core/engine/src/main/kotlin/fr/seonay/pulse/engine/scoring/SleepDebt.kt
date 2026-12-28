package fr.seonay.pulse.engine.scoring

import fr.seonay.pulse.engine.domain.SleepGoal
import kotlin.math.max

/**
 * Sleep debt over 7 rolling nights, the last included (Swift `SleepDebt`): the weighted sum of the gaps to the goal, the
 * last night in full and each older one a seventh less; a surplus repays half; nights without data or incomplete do not
 * count; never negative.
 */
object SleepDebt {
    const val WINDOW_NIGHTS = 7
    private const val SURPLUS_REPAYMENT = 0.5
    private const val SHARE_OF_SLEEP_FACTOR = 0.30

    /** A night in the window: its age in days (0 = this morning's night) and its minutes asleep. */
    data class Night(
        val age: Int,
        val asleepMinutes: Int,
    )

    /** The debt in minutes, rounded; nights outside the window (negative age or ≥ 7) and incomplete nights are ignored. */
    fun minutes(
        nights: List<Night>,
        goalMinutes: Int,
    ): Int {
        val counted = nights.filter { it.age in 0 until WINDOW_NIGHTS && !SleepGoal.isIncompleteNight(it.asleepMinutes) }
        val weighted =
            counted.fold(0.0) { total, night ->
                val gap = (goalMinutes - night.asleepMinutes).toDouble()
                total + weight(night.age) * (if (gap < 0) gap * SURPLUS_REPAYMENT else gap)
            }
        return max(0, roundHalfAwayFromZero(weighted).toInt())
    }

    /** The debt score, from 100 (no debt) to 0 (a whole night of goal behind, or more). */
    fun score(
        debtMinutes: Int,
        goalMinutes: Int,
    ): Double {
        if (goalMinutes <= 0) return 100.0
        return max(0.0, 1 - debtMinutes.toDouble() / goalMinutes.toDouble()) * 100
    }

    /** The sleep factor: 70% last night, 30% the debt. */
    fun sleepFactor(
        lastNightScore: Double,
        debtScore: Double,
    ): Double = lastNightScore * (1 - SHARE_OF_SLEEP_FACTOR) + debtScore * SHARE_OF_SLEEP_FACTOR

    private fun weight(age: Int): Double = (WINDOW_NIGHTS - age).toDouble() / WINDOW_NIGHTS.toDouble()
}
