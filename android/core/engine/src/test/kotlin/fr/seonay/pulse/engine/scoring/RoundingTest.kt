package fr.seonay.pulse.engine.scoring

import kotlin.test.Test
import kotlin.test.assertEquals

class RoundingTest {
    /** Swift's `rounded()` rounds half away from zero; Kotlin's `round` rounds half to even. */
    @Test
    fun halfRoundsAwayFromZero() {
        assertEquals(65.0, roundHalfAwayFromZero(64.5))
        assertEquals(90.0, roundHalfAwayFromZero(89.5))
        assertEquals(-3.0, roundHalfAwayFromZero(-2.5))
        assertEquals(31.0, roundHalfAwayFromZero(30.5))
        assertEquals(64.0, roundHalfAwayFromZero(64.4))
    }
}
