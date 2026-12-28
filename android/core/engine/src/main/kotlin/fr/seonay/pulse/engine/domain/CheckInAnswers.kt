package fr.seonay.pulse.engine.domain

/** The three morning check-in answers, each from 0 (worst) to 4 (best). */
data class CheckInAnswers(
    val sleep: Int,
    val pain: Int,
    val motivation: Int,
)
