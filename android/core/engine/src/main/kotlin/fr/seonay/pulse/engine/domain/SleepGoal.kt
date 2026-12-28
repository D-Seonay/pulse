package fr.seonay.pulse.engine.domain

/** The sleep goal the sleep factor measures against (`SleepGoal` in PulseDomain). */
object SleepGoal {
    const val DEFAULT_MINUTES = 480

    /** Below this, a recorded night is a watch left on a table, not a short night. */
    const val MINIMUM_NIGHT_MINUTES = 180

    fun isIncompleteNight(asleepMinutes: Int): Boolean = asleepMinutes < MINIMUM_NIGHT_MINUTES
}
