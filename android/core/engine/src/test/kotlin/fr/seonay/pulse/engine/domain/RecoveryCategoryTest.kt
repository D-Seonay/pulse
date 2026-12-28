package fr.seonay.pulse.engine.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class RecoveryCategoryTest {
    @Test
    fun categoryBoundariesMatchSwift() {
        assertEquals(RecoveryCategory.OPTIMAL, RecoveryCategory.of(90.0))
        assertEquals(RecoveryCategory.NORMAL, RecoveryCategory.of(89.0))
        assertEquals(RecoveryCategory.NORMAL, RecoveryCategory.of(65.0))
        assertEquals(RecoveryCategory.MODERATE_FATIGUE, RecoveryCategory.of(64.0))
        assertEquals(RecoveryCategory.MODERATE_FATIGUE, RecoveryCategory.of(40.0))
        assertEquals(RecoveryCategory.OVERREACHED, RecoveryCategory.of(39.0))
    }

    @Test
    fun ceilings() {
        assertEquals(64.0, RecoveryCategory.MODERATE_FATIGUE.ceiling)
        assertNull(RecoveryCategory.OPTIMAL.ceiling)
    }

    @Test
    fun calibrationDescription() {
        assertEquals("ready", CalibrationState.Ready.describe())
        assertEquals("calibrating:7", CalibrationState.Calibrating(7).describe())
    }

    @Test
    fun incompleteNight() {
        assertTrue(SleepGoal.isIncompleteNight(179))
        assertFalse(SleepGoal.isIncompleteNight(180))
    }
}
