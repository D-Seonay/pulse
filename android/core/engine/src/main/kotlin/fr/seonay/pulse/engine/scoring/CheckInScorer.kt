package fr.seonay.pulse.engine.scoring

import fr.seonay.pulse.engine.domain.CheckInAnswers

/** Check-in score weighted sleep 40 / pain 35 / motivation 25, rounded to an integer (Swift `CheckInScorer`). */
object CheckInScorer {
    fun score(answers: CheckInAnswers): Double =
        RecoveryScore.rounded(
            normalized(answers.sleep) * 0.40 + normalized(answers.pain) * 0.35 + normalized(answers.motivation) * 0.25,
        )

    private fun normalized(answer: Int): Double = answer.coerceIn(0, 4).toDouble() * 25
}
