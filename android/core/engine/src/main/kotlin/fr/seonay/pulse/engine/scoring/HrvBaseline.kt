package fr.seonay.pulse.engine.scoring

import fr.seonay.pulse.engine.domain.HrvMetric
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.max

/**
 * HRV baseline: median and median absolute deviation (MAD × 1.4826) of `ln(HRV)` over the retained nights (Swift
 * `HRVBaseline`). The median and the MAD ignore an outlier night; the factor makes the MAD comparable to a standard
 * deviation. The engine only compares a night with the user's own baseline, so the same maths serve SDNN (Apple Health)
 * and RMSSD (Health Connect), as long as a baseline never mixes the two.
 */
class HrvBaseline(
    /** The median of `ln(HRV)`. */
    val center: Double,
    /** The MAD of `ln(HRV)` × 1.4826, at least [SPREAD_FLOOR]. */
    val spread: Double,
    val nights: Int,
) {
    /** The typical HRV of the baseline, in ms. */
    val typicalMs: Double get() = exp(center)

    fun zScore(valueMs: Double): Double = (ln(valueMs) - center) / spread

    companion object {
        /** Minimum number of valid nights to build a baseline. */
        const val MINIMUM_NIGHTS = 5

        /** Floor of the spread in log units, to avoid an exploding z-score. */
        const val SPREAD_FLOOR = 0.05

        /** A night with fewer HRV samples than this is set aside from the baseline when enough other nights remain. */
        const val MINIMUM_SAMPLES_PER_NIGHT = 2

        private const val MAD_SCALE = 1.4826

        fun from(
            valuesMs: List<Double>,
            metric: HrvMetric = HrvMetric.SDNN,
        ): HrvBaseline? {
            val logs = valuesMs.filter { isValid(it, metric) }.map { ln(it) }
            if (logs.size < MINIMUM_NIGHTS) return null
            val center = median(logs)
            val mad = median(logs.map { abs(it - center) })
            return HrvBaseline(center = center, spread = max(mad * MAD_SCALE, SPREAD_FLOOR), nights = logs.size)
        }

        /**
         * True if the value is in `]0, 300]` ms. The range is the same for RMSSD as for SDNN: nightly RMSSD stays well
         * below 300 ms, and a single range keeps the reference cases valid for both metrics (A1 plan decision).
         */
        @Suppress("UNUSED_PARAMETER")
        fun isValid(
            valueMs: Double,
            metric: HrvMetric = HrvMetric.SDNN,
        ): Boolean = valueMs > 0 && valueMs <= 300

        /** True if the night has enough samples for the baseline; an unknown count passes. */
        fun isWellSampled(sampleCount: Int?): Boolean = sampleCount == null || sampleCount >= MINIMUM_SAMPLES_PER_NIGHT

        private fun median(values: List<Double>): Double {
            val sorted = values.sorted()
            val middle = sorted.size / 2
            return if (sorted.size % 2 == 0) (sorted[middle - 1] + sorted[middle]) / 2 else sorted[middle]
        }
    }
}
