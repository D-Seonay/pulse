package fr.seonay.pulse.engine.cases

import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** Reads the reference cases the Swift engine generates (`shared/engine-cases/`, see its README). */
object EngineCases {
    /** Swift's encoder omits `nil` values: an absent key reads as `null`. Unknown keys fail, so a schema drift is seen. */
    val json = Json { explicitNulls = false }

    val directory: File
        get() =
            File(
                requireNotNull(System.getProperty("pulse.engineCases")) {
                    "The pulse.engineCases system property is set by the Gradle test task"
                },
            )

    fun <T> read(
        relativePath: String,
        deserializer: DeserializationStrategy<T>,
    ): T = decode(directory.resolve(relativePath).readText(), deserializer)

    fun <T> decode(
        text: String,
        deserializer: DeserializationStrategy<T>,
    ): T = json.decodeFromString(deserializer, text)

    /** The `.json` files of a folder of [directory], sorted by name. */
    fun jsonFiles(folder: String): List<File> =
        directory
            .resolve(folder)
            .listFiles { file -> file.extension == "json" }
            .orEmpty()
            .sortedBy { it.name }
}

/** Swift and Kotlin agree on decimals to this tolerance; integers and categories must be equal. */
const val TOLERANCE = 1e-9

fun assertClose(
    expected: Double,
    actual: Double,
    message: String,
) {
    assertTrue(kotlin.math.abs(expected - actual) <= TOLERANCE, "$message: expected $expected, got $actual")
}

fun assertClose(
    expected: Double?,
    actual: Double?,
    message: String,
) {
    if (expected == null || actual == null) {
        assertEquals(expected, actual, message)
    } else {
        assertClose(expected, actual, message)
    }
}

@Serializable
data class ScorerCases(
    val hrvScore: List<HrvCase>,
    val restingHeartRateScore: List<RestingHeartRateCase>,
    val sleepScore: List<SleepCase>,
    val checkInScore: List<CheckInCase>,
    val recoveryScoreRounded: List<RoundingCase>,
    val feeling: List<FeelingCase>,
) {
    @Serializable
    data class HrvCase(
        val zScore: Double,
        val score: Double,
    )

    @Serializable
    data class RestingHeartRateCase(
        val todayBpm: Double,
        val baselineMeanBpm: Double,
        val score: Double,
    )

    @Serializable
    data class SleepCase(
        val asleepMinutes: Int,
        val deepMinutes: Int? = null,
        val targetMinutes: Int,
        val score: Double,
    )

    @Serializable
    data class CheckInCase(
        val sleep: Int,
        val pain: Int,
        val motivation: Int,
        val score: Double,
    )

    @Serializable
    data class RoundingCase(
        val raw: Double,
        val rounded: Double,
    )

    @Serializable
    data class FeelingCase(
        val measured: Double,
        val checkInScore: Double,
        val points: Double,
    )
}

@Serializable
data class BaselineCases(
    val cases: List<Case>,
) {
    @Serializable
    data class Case(
        val name: String,
        val valuesMs: List<Double>,
        val result: Result? = null,
    )

    @Serializable
    data class Result(
        val center: Double,
        val spread: Double,
        val nights: Int,
        val typicalMs: Double,
        val zScores: List<ZScore>,
    )

    @Serializable
    data class ZScore(
        val valueMs: Double,
        val zScore: Double,
    )
}

@Serializable
data class SleepDebtCases(
    val minutes: List<DebtCase>,
    val sleepFactor: List<SleepFactorCase>,
) {
    @Serializable
    data class DebtCase(
        val name: String,
        val nights: List<Night>,
        val goalMinutes: Int,
        val minutes: Int,
        val score: Double,
    )

    @Serializable
    data class Night(
        val age: Int,
        val asleepMinutes: Int,
    )

    @Serializable
    data class SleepFactorCase(
        val lastNightScore: Double,
        val debtScore: Double,
        val factor: Double,
    )
}
