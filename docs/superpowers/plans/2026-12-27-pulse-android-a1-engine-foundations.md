# Pulse Android A1: foundations and recovery engine, implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Create the Android Gradle project with a pure Kotlin engine module whose recovery score matches the Swift
engine exactly, proven by reference cases the Swift engine generates, with both sides checked in CI.

**Architecture:** `android/` holds a Gradle build; A1 adds only `:core:engine`, a plain Kotlin/JVM module (no Android
SDK) with the domain subset and the recovery engine. The Swift engine's tests generate JSON reference cases under
`shared/engine-cases/`; they fail when a committed file no longer matches Swift's output. The Kotlin tests read the
same files and must reproduce them.

**Tech Stack:** Kotlin/JVM (latest stable), Gradle wrapper (latest stable) with a version catalog, kotlinx.serialization
JSON, JUnit 5 with `kotlin.test`, ktlint Gradle plugin; Swift Testing on the Swift side; GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-26-pulse-android-v1-design.md` (§3, §6, §12). Roadmap:
`docs/superpowers/plans/2026-12-27-pulse-android-roadmap.md`.

## Global Constraints

- Repository rules in `AGENTS.md` apply: English only in code, comments, tests, commits and docs; one branch and one PR
  for A1 (branch `android-a1`, from `origin/master`, in a separate worktree); never commit to `master`; no AI
  attribution; never merge without Mathéo's explicit go.
- iOS must not regress: on the Swift side only **add** test files under
  `Packages/PulseRecoveryEngine/Tests/PulseRecoveryEngineTests/EngineCases/`; no change to engine sources, except
  making a declaration visible to tests if `@testable import` is not enough. SwiftLint `--strict` applies to them (140
  columns, 400 lines per file, 50 lines per function body).
- Swift does not run on Mathéo's Windows PC. Swift tests run only in CI (`make -k test-packages`, job
  `Lint et tests des packages`). Gradle runs locally with `JAVA_HOME` = Android Studio's bundled JBR.
- Kotlin package root: `fr.seonay.pulse.engine`. JVM toolchain 17. Versions pinned in `android/gradle/libs.versions.toml`.
- Raw values stay identical to Swift: factors `hrv`, `restingHeartRate`, `sleep`; categories `optimal`, `normal`,
  `moderateFatigue`, `overreached`; sources `overnightLowest`, `appleNearWake`; calibration text `ready` /
  `calibrating:N`.
- Kotlin matches Swift **exactly**: integers and categories equal, doubles within `1e-9`.
- Swift's `Double.rounded()` rounds half away from zero; Kotlin's `kotlin.math.round` rounds half to even. All Kotlin
  rounding that mirrors Swift goes through one helper `roundHalfAwayFromZero`.
- The cycle (luteal phase) logic is **not** ported: Kotlin's calculator behaves as Swift's with `cycle: nil`.
- New GitHub Actions steps pin actions by commit SHA with the version in a comment, like the existing ones.
- The existing CI job names must not change.

## Review Focus

1. **Half-way rounding** (64.5, 89.5, a debt of exactly 30.5 min): must round up like Swift → pinned in `scorers.json`
   and `sleep-debt.json` cases (Task 3) and a Kotlin unit test of the helper (Task 4).
2. **Day offsets across the daylight-saving change** (Europe/Paris, 25 October 2026): a window spanning it must count
   calendar days, not 24-hour periods → recovery case `dst-window` (Task 5).
3. **Duplicate nights for one day in the history**: Swift counts both; Kotlin must not deduplicate → recovery case
   `duplicate-night` (Task 5).
4. **Nights dated on or after the computed day in the history**: excluded from every window → recovery case
   `future-night` (Task 5).
5. **Absent optional keys in case JSON** (Swift's encoder omits `nil`): the Kotlin reader must read them as `null`, not
   fail → Kotlin reader test (Task 4).

---

### Task 1: Gradle project, engine module and domain types

**Files:**
- Create: `android/settings.gradle.kts`, `android/build.gradle.kts`, `android/gradle.properties`,
  `android/gradle/libs.versions.toml`, `android/gradlew`, `android/gradlew.bat`, `android/gradle/wrapper/*`,
  `android/.gitignore`, `android/.editorconfig`, `android/README.md`
- Create: `android/core/engine/build.gradle.kts`
- Create: `android/core/engine/src/main/kotlin/fr/seonay/pulse/engine/domain/` `Factor.kt`, `RecoveryCategory.kt`,
  `CalibrationState.kt`, `NightSample.kt` (with `SleepSummary`, `RestingHeartRateSource`, `HrvMetric`),
  `CheckInAnswers.kt`, `SleepGoal.kt`
- Test: `android/core/engine/src/test/kotlin/fr/seonay/pulse/engine/domain/RecoveryCategoryTest.kt`
- Modify: `AGENTS.md` (Layout table: rows for `android/` and `shared/engine-cases/`; "Verifying a change": the Gradle
  command)

**Interfaces:**
- Produces (all `@Serializable` where they appear in case files, with `@SerialName` = the Swift raw value):
  - `enum class Factor { HRV, RESTING_HEART_RATE, SLEEP }`
  - `enum class RecoveryCategory { OPTIMAL, NORMAL, MODERATE_FATIGUE, OVERREACHED }` with
    `companion fun of(score: Double): RecoveryCategory` (≥ 90 optimal, ≥ 65 normal, ≥ 40 moderate fatigue, else
    overreached) and `val ceiling: Double?` (39, 64, 89, null for optimal)
  - `sealed interface CalibrationState { data class Calibrating(val nights: Int); data object Ready }` with
    `fun CalibrationState.describe(): String` → `"ready"` / `"calibrating:N"`
  - `enum class RestingHeartRateSource { OVERNIGHT_LOWEST, APPLE_NEAR_WAKE }`
  - `enum class HrvMetric { SDNN, RMSSD }`
  - `data class SleepSummary(val asleepMinutes: Int, val deepMinutes: Int? = null)`
  - `data class NightSample(val day: LocalDate, val hrvMs: Double? = null, val hrvMetric: HrvMetric = HrvMetric.SDNN,
    val hrvSampleCount: Int? = null, val restingHeartRate: Double? = null,
    val restingHeartRateSource: RestingHeartRateSource? = null, val appleRestingHeartRate: Double? = null,
    val sleep: SleepSummary? = null)` (domain type, not serialized directly: the case reader of Task 4 maps Swift's
    `sdnnMs` / `sdnnSampleCount` onto it)
  - `data class CheckInAnswers(val sleep: Int, val pain: Int, val motivation: Int)`
  - `object SleepGoal { const val DEFAULT_MINUTES = 480; const val MINIMUM_NIGHT_MINUTES = 180;
    fun isIncompleteNight(asleepMinutes: Int): Boolean }` (true below 180)

- [ ] **Step 1: Create the Gradle wrapper.** No Gradle is installed: download the latest stable Gradle binary zip into
  the session scratchpad, unzip it, and from `android/` run `<gradle>/bin/gradle wrapper --gradle-version <version>`.
  Then `git update-index --chmod=+x android/gradlew` once the file is added.
- [ ] **Step 2: Write the build.** `settings.gradle.kts` includes `:core:engine`; root project name `pulse-android`.
  `core/engine` applies `kotlin("jvm")`, the kotlinx.serialization plugin and the ktlint plugin; JUnit 5 platform;
  the test task sets `systemProperty("pulse.engineCases", rootDir.resolve("../shared/engine-cases").absolutePath)` and
  declares that folder as a test input. `.gitignore` ignores `.gradle/`, `build/`, `local.properties`, `.idea/`,
  `*.iml`. `README.md`: what the folder is, how to run `./gradlew check` with Android Studio's JBR, link to the spec.
- [ ] **Step 3: Write the failing test** `RecoveryCategoryTest`:

```kotlin
@Test fun categoryBoundariesMatchSwift() {
    assertEquals(RecoveryCategory.OPTIMAL, RecoveryCategory.of(90.0))
    assertEquals(RecoveryCategory.NORMAL, RecoveryCategory.of(89.0))
    assertEquals(RecoveryCategory.NORMAL, RecoveryCategory.of(65.0))
    assertEquals(RecoveryCategory.MODERATE_FATIGUE, RecoveryCategory.of(64.0))
    assertEquals(RecoveryCategory.MODERATE_FATIGUE, RecoveryCategory.of(40.0))
    assertEquals(RecoveryCategory.OVERREACHED, RecoveryCategory.of(39.0))
}
@Test fun ceilings() {
    assertEquals(64.0, RecoveryCategory.MODERATE_FATIGUE.ceiling)
    assertNull(RecoveryCategory.OPTIMAL.ceiling)
}
@Test fun calibrationDescription() {
    assertEquals("ready", CalibrationState.Ready.describe())
    assertEquals("calibrating:7", CalibrationState.Calibrating(7).describe())
}
@Test fun incompleteNight() {
    assertTrue(SleepGoal.isIncompleteNight(179))
    assertFalse(SleepGoal.isIncompleteNight(180))
}
```

- [ ] **Step 4: Run** `cd android && ./gradlew :core:engine:test` → FAIL (unresolved references).
- [ ] **Step 5: Implement the domain types** listed in Interfaces.
- [ ] **Step 6: Run** `./gradlew check` → BUILD SUCCESSFUL (tests and ktlint).
- [ ] **Step 7: Update `AGENTS.md`** (Layout rows, verification command `cd android && ./gradlew check`).
- [ ] **Step 8: Commit** (`git add` each new file by name) — "Add the Android Gradle project and engine domain types".

### Task 2: Android CI job

**Files:**
- Modify: `.github/workflows/ci.yml`

**Interfaces:**
- Produces: a job named `Android` (job id `android`) and a `changes` output `android`.

- [ ] **Step 1: Sort the files.** In the `changes` job add an `android` output and flag. `android=true` for
  `android/*`, `shared/engine-cases/*`, `Packages/PulseContent/Sources/PulseContent/Resources/*` and
  `.github/workflows/ci.yml`, and when the base is unreadable. Add `android/*` to the list that does **not** set
  `app=true` (an Android-only change must not start the Xcode jobs). `shared/engine-cases/*` keeps setting `app=true`:
  the Swift tests read it.
- [ ] **Step 2: Add the job** `android`: `needs: changes`, `if: needs.changes.outputs.android == 'true'`,
  `runs-on: ubuntu-latest`, `timeout-minutes: 20`, `working-directory: android`; checkout (same pinned SHA), Temurin
  JDK 21 via `actions/setup-java`, `gradle/actions/setup-gradle`, then `./gradlew check --no-daemon`. Look up the
  current release SHAs with `gh api repos/<owner>/<repo>/releases/latest` and pin them with a version comment.
- [ ] **Step 3: Validate the workflow**: `npx --yes @action-validator/cli .github/workflows/ci.yml` → no error.
- [ ] **Step 4: Commit** — "Run the Android build and tests in CI". The check is verified on the PR (Task 7).

### Task 3: Swift reference-case store and scalar cases

**Files:**
- Create: `Packages/PulseRecoveryEngine/Tests/PulseRecoveryEngineTests/EngineCases/EngineCaseStore.swift`
- Create: `.../EngineCases/ScorerCaseTests.swift`, `.../EngineCases/BaselineAndDebtCaseTests.swift`
- Create: `shared/engine-cases/README.md`; generated: `shared/engine-cases/scorers.json`,
  `shared/engine-cases/hrv-baseline.json`, `shared/engine-cases/sleep-debt.json`
- Modify: `.github/workflows/ci.yml` (job `packages`: env on the "Package tests" step, artifact upload on failure)

**Interfaces:**
- Produces `enum EngineCaseStore` (test-only):
  - `static var directory: URL` — `shared/engine-cases/` found from `#filePath` (walk up to the folder containing
    `Packages/`).
  - `static func verify<T: Encodable>(_ value: T, at relativePath: String) throws` — encodes `value` with
    `encoder`, compares the bytes to the committed file; on a difference or a missing file it writes the new bytes to
    `$PULSE_ENGINE_CASES_OUT/<relativePath>` (default `NSTemporaryDirectory()/engine-cases-out`) and records an
    `Issue` naming the file; with `PULSE_WRITE_ENGINE_CASES=1` it overwrites the committed file instead.
  - `static func read<T: Decodable>(_ type: T.Type, at relativePath: String) throws -> T`
  - `static var encoder: JSONEncoder` — `.prettyPrinted, .sortedKeys, .withoutEscapingSlashes`, dates as `yyyy-MM-dd`
    in Europe/Paris (same formatter as `RecoveryScenario.decoder`); `static var decoder` = `RecoveryScenario.decoder`.
- Produces the JSON shapes Task 4 reads (keys exactly):
  - `scorers.json`: `{"hrvScore":[{"zScore","score"}], "restingHeartRateScore":[{"todayBpm","baselineMeanBpm","score"}],
    "sleepScore":[{"asleepMinutes","deepMinutes"?,"targetMinutes","score"}], "checkInScore":[{"sleep","pain",
    "motivation","score"}], "recoveryScoreRounded":[{"raw","rounded"}], "feeling":[{"measured","checkInScore",
    "points"}]}`
  - `hrv-baseline.json`: `{"cases":[{"name","valuesMs":[…],"result"?:{"center","spread","nights","typicalMs",
    "zScores":[{"valueMs","zScore"}]}}]}` (no `result` when the baseline is `nil`)
  - `sleep-debt.json`: `{"minutes":[{"name","nights":[{"age","asleepMinutes"}],"goalMinutes","minutes","score"}],
    "sleepFactor":[{"lastNightScore","debtScore","factor"}]}`

- [ ] **Step 1: Write `EngineCaseStore`** as specified.
- [ ] **Step 2: Write `ScorerCaseTests.verifyScorerCases`** building the grids from integer loops (no accumulated
  floating error) and calling `EngineCaseStore.verify(…, at: "scorers.json")`:
  - HRV: `zScore = Double(i) / 10` for `i in -40...20`.
  - Resting HR: `baselineMeanBpm = 50`, `todayBpm = 40 + Double(i) / 2` for `i in 0...60`.
  - Sleep: asleep `[0, 60, 179, 180, 300, 420, 450, 480, 540, 600]` × deep `[nil, 0, 45, 90, 150]` × target
    `[420, 480, 540]`.
  - Check-in: every combination of `0...4`, plus `(-1, 2, 2)` and `(5, 2, 2)` (clamped).
  - Rounding: raw `[0, 0.49, 0.5, 64.4, 64.5, 89.5, 99.6, 100.4, -3, 150]`.
  - Feeling: measured `[0, 20, 39, 40, 50, 64, 64.6, 65, 80, 89, 90, 100]` × check-in `[0, 25, 50, 75, 100]`.
- [ ] **Step 3: Write `BaselineAndDebtCaseTests`** with two tests:
  - `verifyHRVBaselineCases`: cases `four-nights` `[50,52,48,51]` (nil); `five-identical` `[50,50,50,50,50]` (spread
    floor); `odd-count` `[40,45,50,55,60,65,70]`; `even-count` `[40,45,50,55,60,65]`; `outlier`
    `[50,51,49,50,52,120]`; `invalid-values-filtered` `[0,-5,301,50,51,49,50,52]`; `boundary-300` `[300,290,280,270,
    260]`. `zScores` for values `[30, 50, 80]`.
  - `verifySleepDebtCases`: `empty`; `one-hour-short-last-night` `[(0,420)]`; `thirty-short-every-night` ages `0...6` at
    450; `surplus-repays-half` `[(0,540),(1,420)]`; `incomplete-night-ignored` `[(0,120),(1,420)]`;
    `outside-window-ignored` `[(-1,300),(7,300),(0,480)]`; `rounds-half-up` `[(0,449),(0,481)]` (31 − 0.5 = exactly
    30.5 → 31; half-to-even would give 30); `goal-420` and `goal-540` variants of `thirty-short-every-night`. `sleepFactor` pairs `(100,100)`, `(80,50)`, `(0,100)`.
- [ ] **Step 4: Write `shared/engine-cases/README.md`**: what the files are, that Swift is the source of truth, how a
  case is added (on Windows: push, let CI fail, download the `engine-cases` artifact with
  `gh run download <run-id> -n engine-cases -D shared/engine-cases`, review the diff, commit; on a Mac:
  `PULSE_WRITE_ENGINE_CASES=1 swift test --package-path Packages/PulseRecoveryEngine`), and that a change to either
  engine lands with the cases updated.
- [ ] **Step 5: CI artifact.** On the `packages` job's "Package tests" step set
  `PULSE_ENGINE_CASES_OUT: ${{ runner.temp }}/engine-cases-out`; add a step `if: failure()` uploading that folder with
  `actions/upload-artifact` (pinned SHA), name `engine-cases`, `if-no-files-found: ignore`.
- [ ] **Step 6: Bootstrap the files.** Commit, push `android-a1`, open a **draft** PR. The package tests fail because
  the JSON files do not exist yet (expected). Download the artifact into `shared/engine-cases/`, read the diff (values
  plausible: e.g. `hrvScore` at `zScore` 0.5 is 100, check-in (4,4,4) is 100), commit, push → `Lint et tests des
  packages` green.

### Task 4: Kotlin case reader and scorers

**Files:**
- Create: `android/core/engine/src/main/kotlin/fr/seonay/pulse/engine/scoring/` `Rounding.kt`, `RecoveryScore.kt`,
  `HrvScorer.kt`, `RhrScorer.kt`, `SleepScorer.kt`, `CheckInScorer.kt`, `FeelingAdjustment.kt`, `SleepDebt.kt`,
  `HrvBaseline.kt`
- Create: `android/core/engine/src/test/kotlin/fr/seonay/pulse/engine/cases/EngineCases.kt` (reader and `@Serializable`
  case models)
- Test: `.../cases/ScorerCasesTest.kt`, `.../cases/BaselineAndDebtCasesTest.kt`, `.../cases/EngineCasesReaderTest.kt`,
  `.../scoring/RoundingTest.kt`

**Interfaces:**
- Consumes: Task 1 domain types; Task 3 JSON shapes.
- Produces:
  - `fun roundHalfAwayFromZero(x: Double): Double` (internal)
  - `object RecoveryScore { fun rounded(raw: Double): Double }` — round, then clamp to 0…100
  - `object HrvScorer { fun score(zScore: Double): Double }`, `object RhrScorer { fun score(todayBpm: Double,
    baselineMeanBpm: Double): Double }`, `object SleepScorer { fun score(asleepMinutes: Int, deepMinutes: Int?,
    targetMinutes: Int = SleepGoal.DEFAULT_MINUTES): Double }`, `object CheckInScorer { fun score(answers:
    CheckInAnswers): Double }` — same tiers and weights as the Swift files of the same names
  - `object FeelingAdjustment { const val CAP = 5.0; data class Result(val measured: Double, val points: Double)
    { val score: Double }; fun apply(measured: Double, checkInScore: Double): Result }`
  - `object SleepDebt { const val WINDOW_NIGHTS = 7; data class Night(val age: Int, val asleepMinutes: Int);
    fun minutes(nights: List<Night>, goalMinutes: Int): Int; fun score(debtMinutes: Int, goalMinutes: Int): Double;
    fun sleepFactor(lastNightScore: Double, debtScore: Double): Double }`
  - `class HrvBaseline(val center: Double, val spread: Double, val nights: Int)` with `fun zScore(valueMs: Double):
    Double`, `val typicalMs: Double`, and companion `MINIMUM_NIGHTS = 5`, `SPREAD_FLOOR = 0.05`,
    `MINIMUM_SAMPLES_PER_NIGHT = 2`, `fun from(valuesMs: List<Double>, metric: HrvMetric = HrvMetric.SDNN):
    HrvBaseline?`, `fun isValid(valueMs: Double, metric: HrvMetric = HrvMetric.SDNN): Boolean` (`]0, 300]` ms for
    both metrics; the RMSSD range is this plan's decision, documented in the KDoc), `fun isWellSampled(sampleCount:
    Int?): Boolean`
  - Test helper `object EngineCases { fun <T> read(relativePath: String, deserializer: DeserializationStrategy<T>): T }`
    reading from `System.getProperty("pulse.engineCases")`, with `Json { explicitNulls = false }` (unknown keys fail)

- [ ] **Step 1: Write the failing tests.**

```kotlin
// RoundingTest
@Test fun halfRoundsAwayFromZero() {
    assertEquals(65.0, roundHalfAwayFromZero(64.5)); assertEquals(90.0, roundHalfAwayFromZero(89.5))
    assertEquals(-3.0, roundHalfAwayFromZero(-2.5)); assertEquals(31.0, roundHalfAwayFromZero(30.5))
}
// EngineCasesReaderTest: a sleepScore entry without "deepMinutes" decodes with deepMinutes == null
// ScorerCasesTest: one @Test per array of scorers.json; each entry asserts the Kotlin result within 1e-9
//   (checkInScore and recoveryScoreRounded exactly), the message naming the inputs
// BaselineAndDebtCasesTest: per hrv-baseline case, null iff "result" absent, else center, spread, nights,
//   typicalMs and each zScore within 1e-9; per sleep-debt case, minutes exactly and score within 1e-9; sleepFactor
```

- [ ] **Step 2: Run** `./gradlew :core:engine:test` → FAIL (unresolved references).
- [ ] **Step 3: Implement** the objects above by porting the Swift files one to one (same constants, same order of
  operations so doubles match).
- [ ] **Step 4: Run** `./gradlew check` → BUILD SUCCESSFUL.
- [ ] **Step 5: Commit** — "Port the recovery scorers to Kotlin, checked against the Swift cases".

### Task 5: Swift recovery cases

**Files:**
- Create: `Packages/PulseRecoveryEngine/Tests/PulseRecoveryEngineTests/EngineCases/RecoveryCaseTests.swift`
- Create (inputs, then expected generated): `shared/engine-cases/recovery/<name>.json`

**Interfaces:**
- Produces the recovery case shape (keys exactly; Swift's `NightSample` keys inside `today` and `history`):
  `{"name", "input": {"day", "today", "history": [], "sleepGoalMinutes", "checkIn"?: {"sleep","pain","motivation"}},
  "expected"?: {"outcome": "measured"|"needsCheckIn", "missing": [], "score"?, "category"?, "calibration"?,
  "factors"?: [{"factor","score","weight","todayValue","baselineValue"?}], "feeling"?: {"measured","points"},
  "insight"?: {"hrvBaselineNights","hrvSetAsideNights","restingHeartRateSource"?,"sleepDebtMinutes"?}}}`

- [ ] **Step 1: Write `RecoveryCaseTests.verifyRecoveryCases`**: for every `recovery/*.json`, decode the input
  (`expected` optional), run `RecoveryCalculator(calendar: TestCalendar.paris).compute(day:today:history:
  sleepGoalMinutes:checkIn:)` with no cycle, build the expected block from the outcome, and
  `EngineCaseStore.verify` the whole case (input re-encoded canonically) at its path. Fail if the folder holds fewer
  than 20 files.
- [ ] **Step 2: Write the inputs** (no `expected`; all dates `YYYY-MM-DD`; sleep goal 480 unless stated):
  - The six existing fixtures, converted: `good-night`, `bad-night`, `missing-hrv`, `eight-nights`, `three-nights`,
    `no-data` (copy `history` and `today` from `Fixtures/scenario-*.json`).
  - `calibrating-seven-nights` (7 valid nights in the 28 days), `spread-floor` (14 identical SDNN values),
    `sleep-only` (no HRV, no resting HR), `hrv-only` (→ check-in), `rhr-overnight-lowest-falls-back-to-apple`
    (today `overnightLowest` with `appleRestingHeartRate`, only 2 overnight nights in the window but 5 Apple ones),
    `incomplete-night` (today 150 min asleep), `sleep-without-stages`, `sleep-goal-420`, `invalid-sdnn-today`
    (today 350 ms), `set-aside-nights` (6 nights with `sdnnSampleCount` 1 among 14), `feeling-lowers-category`
    (measured ~66, check-in (0,0,0)), `feeling-capped-at-ceiling` (measured 62, check-in (4,4,4)),
    `dst-window` (day 2026-10-29, nights 2026-10-15 to 2026-10-28), `duplicate-night` (one day twice in history),
    `future-night` (a history night dated the computed day and one the day after).
- [ ] **Step 3: Commit, push**, let CI fail, download the `engine-cases` artifact into `shared/engine-cases/`, check the
  six converted cases against their old fixtures (same `score`, `category`, `calibration`, `missing`), commit, push →
  `Lint et tests des packages` green.

### Task 6: Kotlin recovery calculator

**Files:**
- Create: `android/core/engine/src/main/kotlin/fr/seonay/pulse/engine/recovery/` `RecoveryCalculator.kt`,
  `RecoveryCalculatorFactors.kt`, `RecoveryResult.kt`
- Test: `android/core/engine/src/test/kotlin/fr/seonay/pulse/engine/cases/RecoveryCasesTest.kt`,
  `android/core/engine/src/test/kotlin/fr/seonay/pulse/engine/recovery/HrvMetricTest.kt`

**Interfaces:**
- Consumes: Tasks 1 and 4; Task 5 JSON shape. The reader's `@Serializable` night model carries every key Swift's
  `NightSample` and `SleepSummary` can emit (`day`, `sdnnMs`, `sdnnSampleCount`, `restingHeartRate`,
  `restingHeartRateSource`, `appleRestingHeartRate`, `sleep` with `asleepMinutes`, `deepMinutes`, `coreMinutes`,
  `remMinutes`, `unspecifiedMinutes`, `awakeMinutes`) and maps onto the domain `NightSample` (`sdnnMs` → `hrvMs`,
  `sdnnSampleCount` → `hrvSampleCount`, metric `SDNN`).
- Produces:
  - `data class FactorScore(val factor: Factor, val score: Double, val weight: Double, val todayValue: Double,
    val baselineValue: Double?)`
  - `data class RecoveryInsight(val hrvBaselineNights: Int, val hrvSetAsideNights: Int,
    val restingHeartRateSource: RestingHeartRateSource?, val sleepDebtMinutes: Int?)`
  - `data class RecoveryResult(val day: LocalDate, val score: Double, val category: RecoveryCategory,
    val factors: List<FactorScore>, val missing: List<Factor>, val calibration: CalibrationState,
    val insight: RecoveryInsight, val feeling: FeelingAdjustment.Result?)`
  - `sealed interface RecoveryOutcome { data class Measured(val result: RecoveryResult);
    data class NeedsCheckIn(val missing: List<Factor>) }`
  - `class RecoveryCalculator { fun compute(day: LocalDate, today: NightSample, history: List<NightSample>,
    sleepGoalMinutes: Int = SleepGoal.DEFAULT_MINUTES, checkIn: CheckInAnswers? = null): RecoveryOutcome }` with
    companion `HRV_WINDOW_DAYS = 14`, `CALIBRATION_WINDOW_DAYS = 28`, `CALIBRATION_NIGHTS = 14`,
    `RESTING_HEART_RATE_WINDOW_DAYS = 7`, `RESTING_HEART_RATE_MINIMUM_VALUES = 3`, `fun nominalWeight(factor: Factor)`
    (0.50 / 0.25 / 0.25), `fun isEnoughForScore(present: List<Factor>)`, `fun weightedScore(scores: List<Pair<Factor,
    Double>>): Double`. Day offsets with `ChronoUnit.DAYS.between(night.day, day)`.

- [ ] **Step 1: Write the failing tests.** `RecoveryCasesTest`: one dynamic test per `recovery/*.json` (JUnit 5
  `@TestFactory`), asserting outcome kind, `missing`, and for measured cases `score`, `category`,
  `calibration.describe()`, each factor (factor, score, weight, todayValue, baselineValue), `feeling` and `insight`;
  plus a test that the folder holds at least 20 cases. `HrvMetricTest.baselineNeverMixesMetrics`: 14 history nights in
  SDNN and today in RMSSD → no HRV factor and `missing` contains `HRV`; the same history in RMSSD → HRV factor present.
- [ ] **Step 2: Run** `./gradlew :core:engine:test` → FAIL.
- [ ] **Step 3: Implement** by porting `RecoveryCalculator.swift` and `RecoveryCalculator+Factors.swift` without the
  cycle branches. The only intended difference: HRV windows and calibration keep only nights whose `hrvMetric` equals
  today's (identity for the Swift cases, all SDNN).
- [ ] **Step 4: Run** `./gradlew check` → BUILD SUCCESSFUL.
- [ ] **Step 5: Commit** — "Port the recovery calculator to Kotlin, checked against the Swift cases".

### Task 7: Verify and open the pull request

**Files:** none new.

- [ ] **Step 1: Run** `cd android && ./gradlew clean check` → BUILD SUCCESSFUL; `git status --short` → clean.
- [ ] **Step 2: Push** `git push origin android-a1`, mark the PR ready. Title "Android A1: Gradle project and recovery
  engine". Body: what and why (link the spec and roadmap), then **Manual steps for the maintainer**: add `Android` to
  the required status checks of `master`'s branch protection; no TestFlight build (no iOS app code changed). No
  "To check on iPhone" list.
- [ ] **Step 3: Check CI**: `Fichiers modifiés`, `Lint et tests des packages`, `Android` green; the Xcode build jobs run
  (because `Packages/` changed) and are green. Stop at "green and mergeable": merge only on Mathéo's go.
