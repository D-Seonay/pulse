package fr.seonay.pulse.engine.domain

/** Whether the HRV baseline rests on enough nights (iOS spec §6.3). */
sealed interface CalibrationState {
    /** Fewer than 14 valid nights in the calibration window. */
    data class Calibrating(
        val nights: Int,
    ) : CalibrationState

    data object Ready : CalibrationState
}

/** `"ready"` or `"calibrating:N"`, the text the reference cases use. */
fun CalibrationState.describe(): String =
    when (this) {
        CalibrationState.Ready -> "ready"
        is CalibrationState.Calibrating -> "calibrating:$nights"
    }
