package fr.seonay.pulse.engine.cases

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

class EngineCasesReaderTest {
    @Test
    fun anAbsentOptionalKeyReadsAsNull() {
        val case =
            EngineCases.decode(
                """{"asleepMinutes": 420, "targetMinutes": 480, "score": 87.5}""",
                ScorerCases.SleepCase.serializer(),
            )
        assertNull(case.deepMinutes)
        assertEquals(420, case.asleepMinutes)
    }

    @Test
    fun anUnknownKeyFails() {
        assertFailsWith<IllegalArgumentException> {
            EngineCases.decode("""{"raw": 1.0, "rounded": 1.0, "extra": 2}""", ScorerCases.RoundingCase.serializer())
        }
    }
}
