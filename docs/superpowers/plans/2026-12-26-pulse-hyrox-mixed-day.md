# Hyrox mixed day Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A program day that chains run → station → run…, timed by one continuous stopwatch with a big « Étape suivante » button (also on the Live Activity). Each step's split is stored, and the recap compares every split with the last time.

**Architecture:**
- A `MixedCircuit` value rides on a `.strength` routine day (new synced JSON column `mixedCircuit`, schema V22).
- A new `MixedSessionService` actor, modelled on `RunSessionService`, drives the session:
  - the clock comes from `startedAt`, the pauses and the step ends, through a pure `MixedTimeline`;
  - a local draft makes it survive a crash;
  - an indoor cross-training `HKWorkoutSession` provides heart rate and background life;
  - it has its own Live Activity.
- The finished session is a `.strength` `WorkoutSession` with one `WorkoutSet` per step. A new `MixedSessionFeature` target holds the start, running and recap screens; the app routes a `SessionLaunch` whose day has a circuit to it.

**Tech Stack:** Swift 6, SwiftUI, SwiftData + CloudKit, HealthKit (`HKWorkoutSession`), ActivityKit + App Intents, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-26-pulse-hyrox-mixed-day-design.md`

## Global Constraints

- All identifiers, comments, tests, commit messages and docs are in English. User-facing text is a French source with an English translation in the feature's `Localizable.xcstrings`; `make lint` fails otherwise. Test names follow the existing style (`@Test("…")` descriptions in English).
- **Never run a simulator or a device:** no `xcodebuild test`, `make test`, `make test-app` or `simctl`. Verification uses:
  - `swift test --package-path Packages/<Name>`;
  - `make lint`;
  - `make build-app`;
  - `make build-release` (all with the sandbox disabled).
- SwiftLint strict: lines ≤ 140 characters, files ≤ 400 lines, function bodies ≤ 50 lines. Split files rather than disable rules.
- Schema V22 is lightweight. Synced fields are optional, with no unique constraint. The new synced field is `CD_mixedCircuit` on `CD_StoredRoutineDay`; Mathéo approved it on 2026-12-26.
- No new `SessionKind`, `RoutineDayKind` or `ScheduledDayKind` case. A mixed day is `.strength` with `mixedCircuit != nil`.
- The run exercise id is `running`. A step is a « run » if and only if its `exerciseID == "running"`.
- Tap guard: a step end closer than **2 s** (moving time) to the previous step end is ignored. « Annuler » stays available **5 s** after a tap.
- Health:
  - `HKWorkoutActivityType.crossTraining` and `HKWorkoutSessionLocationType.indoor`;
  - a distance sample = sum of completed run steps' metres;
  - `HKMetadataKeyExternalUUID` = session id.
- Red-day only: on `overreached` a mixed day gets the usual `.replaceWithMobility` advice. Every other adjuster returns a mixed day unchanged, with no adjustment.
- One branch `hyrox-mixed-day` in the worktree `/Users/seonay/.t3/worktrees/fitness/hyrox-mixed-day`:
  - run `git branch --show-current` before each commit;
  - add new files by name;
  - never chain a commit after a command that can fail.

## Review Focus

1. **The app is killed mid-session and reopened.** Expected: the session resumes on the same step with the right total, or offers save/discard; no split is lost or doubled. → Task 2 test `recoveryFromDraftKeepsStepAndTotals`, Task 9 test `reattachResumesOnTheSameStep`.
2. **Double tap or lock-screen tap right after an in-app tap.** Expected: only one step ends. → Task 2 test `stepEndsCloserThanTwoSecondsAreIgnored`, Task 9 test `aSecondAdvanceWithinTwoSecondsIsIgnored`.
3. **A pause that spans a step end, or « Annuler » after a pause.** Expected: paused time is excluded from the split it falls in and from the total, and undo restores the previous step's clock. → Task 2 tests `pauseIsExcludedFromTheStepItFallsIn` and `undoRestoresThePreviousStep`.
4. **An older app version syncing a mixed day.** Expected: it reads a strength day whose exercises are the stations, and never erases the circuit column when it rewrites the day. → Task 3 test `unreadableCircuitColumnIsKept`, Task 6 test `adoptedMixedDayCarriesFallbackStations`.
5. **The ordinary « Stations » day after a mixed session.** Expected: its « La dernière fois » and progression ignore the mixed session (100 wall balls are not the next target). → Task 4 test `lastSetsIgnoreMixedSessions`.

---

### Task 1: Domain — `MixedCircuit` on template and routine days

**Files:**
- Create: `Packages/PulseDomain/Sources/PulseDomain/Training/MixedCircuit.swift`
- Modify:
  - `Packages/PulseDomain/Sources/PulseDomain/Content/ProgramTemplate.swift`: `TemplateDay`, its decoder and init;
  - `Packages/PulseDomain/Sources/PulseDomain/Training/Program.swift`: `RoutineDay` and `Program.init(template:)`.
- Test: `Packages/PulseDomain/Tests/PulseDomainTests/MixedCircuitTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public enum MixedTarget: Sendable, Equatable, Hashable, Codable { case meters(Double), reps(Int), seconds(Int) }
  // JSON: {"meters": 1000} | {"reps": 100} | {"seconds": 60}, like IntervalLength
  public struct MixedStep: Sendable, Equatable, Hashable, Codable {
      public var exerciseID: String          // JSON key "exercise"
      public var target: MixedTarget
      public var loadKg: Double?
      public var isRun: Bool                 // exerciseID == MixedCircuit.runExerciseID
  }
  public struct MixedStepPosition: Sendable, Equatable, Hashable, Codable {
      public var round: Int                  // 1-based
      public var index: Int                  // 0-based index in `steps`
      public var step: MixedStep
  }
  public struct MixedCircuit: Sendable, Equatable, Hashable, Codable {
      public static let runExerciseID = "running"
      public static let roundRange = 1...8
      public static let stepRange = 2...16
      public var rounds: Int
      public var steps: [MixedStep]
      public var sequence: [MixedStepPosition]   // rounds × steps, round-major
      public var runMeters: Double               // sum of run steps' metres over all rounds
      public func withLoad(_ kg: Double?, forStepAt index: Int) -> MixedCircuit
  }
  ```
  - `TemplateDay.mixedCircuit: MixedCircuit?` is decoded with `decodeIfPresent`.
  - `RoutineDay.mixedCircuit: MixedCircuit?` is added as the last init parameter, defaulting to `nil`.
  - `Program.init(template:)` copies it.
  - `RoutineDay.isMixed: Bool { mixedCircuit != nil }`.

- [ ] **Step 1: Write the failing tests** (`@Suite("Mixed circuit")`)
  - `sequenceRepeatsStepsRoundMajor`: 2 rounds × [running 1000 m, ski-erg 1000 m] → `sequence.map { ($0.round, $0.index) } == [(1,0),(1,1),(2,0),(2,1)]`.
  - `runMetersSumsRunStepsOverRounds`: same circuit → `runMeters == 2000`.
  - `targetDecodesFromOneKey`: `{"exercise":"wall-ball","target":{"reps":100},"loadKg":6}` decodes to `MixedStep(exerciseID: "wall-ball", target: .reps(100), loadKg: 6)`, and `{"target":{}}` throws.
  - `templateDayWithoutCircuitDecodesAsBefore`: an existing strength day JSON has `mixedCircuit == nil`.
  - `programFromTemplateCopiesTheCircuit`: `Program(template:now:)` → the day keeps an equal `mixedCircuit` and `isMixed`.
  - `withLoadChangesOnlyThatStep`.
- [ ] **Step 2: Run, expect a compile failure.** `swift test --package-path Packages/PulseDomain --filter MixedCircuit`
- [ ] **Step 3: Implement the types in `MixedCircuit.swift`; add the fields and the copy.**
- [ ] **Step 4: Run, expect PASS.** Then run the whole PulseDomain suite and expect PASS.
- [ ] **Step 5: Commit** `Hyrox mixed day: MixedCircuit on template and routine days`

### Task 2: Domain — mixed draft and the pure `MixedTimeline`

**Files:**
- Create:
  - `Packages/PulseDomain/Sources/PulseDomain/Training/MixedDraft.swift`
  - `Packages/PulseFeatures/Sources/PulseServices/Mixed/MixedTimeline.swift`
- Modify: `Packages/PulseDomain/Sources/PulseDomain/Repositories/RunRepositories.swift` (add `MixedDraftStore` next to `RunDraftStore`)
- Test: `Packages/PulseFeatures/Tests/PulseServicesTests/MixedTimelineTests.swift`

**Interfaces:**
- Consumes: Task 1 types; `RunPause` (existing); `RunClock.movingSeconds(from:pauses:at:)`.
- Produces:
  ```swift
  public struct MixedDraft: Sendable, Equatable, Codable {
      public var sessionID: UUID
      public var programID: UUID?
      public var routineDayID: UUID?
      public var title: String
      public var circuit: MixedCircuit            // with the loads chosen on the start screen
      public var startedAt: Date
      public var pauses: [RunPause]
      public var stepEnds: [Double]               // moving seconds at each completed step's end, ascending
      public var healthKitUUID: UUID?
      public var healthWriteDeferred: Bool
      public var updatedAt: Date
  }
  public protocol MixedDraftStore: Sendable {
      func load() async throws -> MixedDraft?
      func save(_ draft: MixedDraft) async throws
      func clear() async throws
  }
  public struct MixedSplit: Sendable, Equatable { public var position: MixedStepPosition; public var seconds: Double }
  public struct MixedProgress: Sendable, Equatable {
      public var totalSeconds: Double
      public var currentIndex: Int?               // index in circuit.sequence; nil when every step is done
      public var currentStepSeconds: Double       // 0 when done
      public var splits: [MixedSplit]             // completed steps, in order
      public var runSeconds: Double               // sum of run splits
      public var stationSeconds: Double           // sum of station splits
  }
  public enum MixedTimeline {
      public static let minimumStepSeconds: Double = 2
      public static func progress(of draft: MixedDraft, at date: Date) -> MixedProgress
      /// The draft with one more step end at `date`, or nil if the tap falls < 2 s after the previous end (or the start),
      /// while paused, or when every step is done.
      public static func advancing(_ draft: MixedDraft, at date: Date) -> MixedDraft?
      /// The draft without its last step end; nil when none.
      public static func undoing(_ draft: MixedDraft) -> MixedDraft?
  }
  ```

- [ ] **Step 1: Write the failing tests** (`@Suite("Mixed timeline")`, fixed dates, a 2-step × 2-round circuit)
  - `splitsAreDifferencesOfStepEnds`: ends at 300 s and 420 s → splits `[300, 120]`, `currentIndex == 2`, `currentStepSeconds == at − 420`.
  - `stepEndsCloserThanTwoSecondsAreIgnored`: `advancing` at 301.5 s after an end at 300 s returns nil; at 302 s it returns a draft.
  - `pauseIsExcludedFromTheStepItFallsIn`: a 60 s pause inside step 2 → split 2 is wall time − 60, and `totalSeconds` excludes it.
  - `advancingWhilePausedIsRefused`: an open pause → nil.
  - `undoRestoresThePreviousStep`: undo after the 2nd end → `currentIndex == 1`, and the current step's clock counts from the 1st end.
  - `lastStepEndFinishesTheCircuit`: 4 ends → `currentIndex == nil`, `currentStepSeconds == 0`, and `advancing` returns nil.
  - `runAndStationSecondsSplitByRole`.
  - `recoveryFromDraftKeepsStepAndTotals`: encode → decode the draft → same `progress` at the same date.
- [ ] **Step 2: Run, expect FAIL.** `swift test --package-path Packages/PulseFeatures --filter MixedTimeline`
- [ ] **Step 3: Implement.** Moving time comes from `RunClock.movingSeconds`, and step ends are stored in moving seconds, so pauses fall out naturally.
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** `Hyrox mixed day: draft and pure timeline`

### Task 3: Persistence — schema V22, the circuit column and the local draft

**Files:**
- Modify:
  - `Packages/PulsePersistence/Sources/PulsePersistence/Models/StoredRoutineDay.swift`
  - `Schema/PersistenceStack.swift`
  - `Schema/PulseMigrationPlan.swift`
  - `Schema/PulseSchemaV18.swift` … `PulseSchemaV21.swift`
- Create:
  - `Schema/PulseSchemaV22.swift`
  - `Models/StoredMixedDraft.swift`
  - `Repositories/SwiftDataMixedDraftStore.swift`
  - the fingerprint fixture `schema-v22` (same folder and format as `schema-v21`)
- Test:
  - `Packages/PulsePersistence/Tests/PulsePersistenceTests/SchemaFingerprintTests.swift`
  - `ProgramRepositoryTests.swift`
  - new `MixedDraftStoreTests.swift`

**Interfaces:**
- Consumes: Task 1 `MixedCircuit`, Task 2 `MixedDraft` / `MixedDraftStore`.
- Produces:
  - `StoredRoutineDay.mixedCircuit: Data?` (JSON of `MixedCircuit`). It is round-tripped by `apply` / `toDomain`, with the same « never erase an unreadable column » rule as `applyIntervals`.
  - `StoredMixedDraft`, a local model with `id`, `payload: Data` and `updatedAt`, listed in `PersistenceStack.localModels`.
  - `public actor SwiftDataMixedDraftStore: MixedDraftStore`, built like the existing run draft store, with a single row.

- [ ] **Step 1: Freeze V21.** Freeze copies of `StoredProgram`, `StoredRoutineDay` and `StoredRoutineExercise` in `PulseSchemaV21` (the V11 pattern: the three move together because of their relationships). Give V21 explicit `syncedModels` and `localModels` lists, as V20 has. Point V18–V21's lists at the `PulseSchemaV21.*` copies.
- [ ] **Step 2: Write the failing tests.**
  - `v22SchemaMatchesItsFingerprint`.
  - `v22OnlyAddsTheMixedCircuitAndTheDraft`: the added lines' model fields are `{"StoredRoutineDay.mixedCircuit"}` plus the `StoredMixedDraft.*` fields.
  - `mixedCircuitRoundTrips` (ProgramRepositoryTests).
  - `unreadableCircuitColumnIsKept`: put bytes that do not decode into the column, apply the day with `mixedCircuit == nil`, and the bytes are unchanged.
  - `draftStoreSavesLoadsAndClears`.
- [ ] **Step 3: Run, expect FAIL.** `swift test --package-path Packages/PulsePersistence --filter "v22|mixedCircuit|unreadableCircuit|draftStore"`
- [ ] **Step 4: Implement.**
  - Add V22 to the plan and a `.lightweight(V21 → V22)` stage.
  - Generate the `schema-v22` fixture the same way the earlier fixtures were made (see `checkFingerprint`).
  - Update the doc comments on the model counts.
- [ ] **Step 5: Run the whole PulsePersistence suite, expect PASS.**
- [ ] **Step 6: Commit** `Hyrox mixed day: schema V22 (routine day circuit, local draft)`

### Task 4: Persistence — keep mixed sessions out of per-exercise history

**Files:**
- Modify: `Packages/PulsePersistence/Sources/PulsePersistence/Repositories/SwiftDataWorkoutRepository.swift` (`lastSets(for:startedBefore:)`, `recentSessions(for:startedBefore:limit:)`)
- Test: `Packages/PulsePersistence/Tests/PulsePersistenceTests/WorkoutRepositoryTests.swift`

**Interfaces:**
- Consumes: Task 3 column.
- Produces: `func mixedRoutineDayIDs() throws -> Set<UUID>` (internal). It returns the ids of every `StoredRoutineDay` whose `mixedCircuit != nil`, **soft-deleted days included**, so a deleted program's sessions stay excluded. Both queries drop sessions whose `routineDayID` is in that set. (Plan-level decision: this replaces the spec's « orphan » heuristic, because routine days are only soft-deleted.)

- [ ] **Step 1: Write the failing tests.**
  - `lastSetsIgnoreMixedSessions`: a strength session with wall-ball 3×15, then a later session of a mixed day with wall-ball 1×100 → `lastSets(wall-ball)` returns the 3×15 sets.
  - `recentSessionsIgnoreMixedSessions`.
  - `mixedSessionOfADeletedProgramStaysExcluded`.
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement.** Filter the candidates after the fetch; keep the date out of the predicate, as the existing comment explains.
- [ ] **Step 4: Run the PulsePersistence suite, expect PASS.**
- [ ] **Step 5: Commit** `Hyrox mixed day: mixed sessions stay out of per-exercise history`

### Task 5: Content — `running`, mixed-day rules and the Hyrox mixed days

**Files:**
- Modify:
  - `Packages/PulseContent/Sources/PulseContent/Resources/exercises.json`: add `running` and bump `contentVersion` (1.7.0 → 1.8.0);
  - `Resources/Programs/hyrox.json`;
  - `TemplateRules.swift`;
  - `ContentValidator.swift`: new `ContentRule.mixedCircuit` and `expectedExerciseCount`;
  - every count named in AGENTS.md « Adding an exercise »: content and directory tests, README, `site/src/components/sections/numbers-data.ts`;
  - `Packages/PulseFeatures/Sources/PulseServices/Program/TemplateRecommender.swift` (`strengthDaysPerWeek`).
- Test:
  - `Packages/PulseContent/Tests/PulseContentTests/BundledProgramsTests.swift` and `BundledExercisesTests.swift`;
  - `ContentValidatorTests` (or wherever the template rules are tested);
  - `Packages/PulseFeatures/Tests/PulseServicesTests/TemplateRecommenderTests.swift`.

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - **Exercise `running`:** `{"id":"running", name fr « Course », en « Run », pattern "cardio", region "lower", equipment "bodyweight", loadKind "bodyweight", tracksDuration true}`. Alternatives `treadmill`, `air-bike`, `rowing-machine`; 3 cues and 2–3 mistakes in FR/EN; no illustration (SF Symbol fallback, as for the cardio machines without one).
  - **`hyrox.json`:**
    - remove the `intervals` day;
    - add `course-stations`, placed on Friday: `rounds 1`, 8 steps = running 1000 m, ski-erg 1000 m, running 1000 m, sled-push 50 m, running 1000 m, rowing-machine 1000 m, running 1000 m, wall-ball 100 reps;
    - add `simulation`, unplaced: `rounds 1`, 16 steps, each « running 1000 m » followed by one station in this order: ski-erg 1000 m, sled-push 50 m, sled-pull 50 m, burpee-broad-jump 80 m, rowing-machine 1000 m, farmers-carry 200 m, walking-lunge-dumbbell 100 m, wall-ball 100 reps;
    - day names: FR « Course + stations » / « Simulation Hyrox », EN « Run + stations » / « Hyrox simulation »;
    - no loads in the template (`loadKg` absent);
    - `suggestedWeek` = `["functional-strength","easy-run","stations",null,"course-stations","long-run",null]`, `sessionsPerWeek` 5.
  - **Mixed-day rules** in `TemplateRules`:
    - kind strength with `mixedCircuit`, no exercises and no run;
    - `rounds ∈ 1...8`, `steps ∈ 2...16`;
    - at least one run step and one station;
    - every exercise exists;
    - metres `10...5000`, reps `1...150`, seconds `10...1800`;
    - `loadKg` only on `loadKind == .external` exercises;
    - a mixed day may be absent from `suggestedWeek`; other days still must be placed.
  - `strengthDaysPerWeek` counts placed strength days **without** a circuit, so Hyrox stays at 2 and is still never recommended outright.

- [ ] **Step 1: Write and update the failing tests.**
  - `hyroxMatchesItsFrame`: the new `suggestedWeek`; the run days are only `easy-run` and `long-run`; the two mixed days have 8 and 16 steps.
  - `hyroxSimulationFollowsTheRaceOrder`: stations in race order and `runMeters == 8000`.
  - Validator tests, one each, for: a mixed day without a run step; a load on a bodyweight exercise; 0 rounds; an unplaced mixed day accepted; an unplaced strength day still rejected.
  - Exercise count +1.
  - `TemplateRecommenderTests` expects `"hyrox": 2` (unchanged) and `hyroxIsNeverRecommendedOutright` still passes.
- [ ] **Step 2: Run, expect FAIL.** `swift test --package-path Packages/PulseContent` and `--package-path Packages/PulseFeatures --filter TemplateRecommender`
- [ ] **Step 3: Implement the content, the rules and the recommender change.**
- [ ] **Step 4: Run both suites, expect PASS.** Then run `make lint` (localisation and lines) and expect success.
- [ ] **Step 5: Commit** `Hyrox mixed day: running exercise, mixed-day rules and Hyrox mixed days`

### Task 6: Adoption — copy the circuit as is, build the fallback stations

**Files:**
- Modify: `Packages/PulseFeatures/Sources/PulseServices/Program/ProgramAdopter.swift`
- Test: `Packages/PulseFeatures/Tests/PulseServicesTests/ProgramAdopterTests.swift`

**Interfaces:**
- Consumes: Task 1, Task 5 content.
- Produces: in `adopt`, each day with a circuit gets `exercises` = `fallbackExercises(for: circuit)` **before** the usual substitution pass, which applies to them only. The circuit itself is never substituted.
  - `fallbackExercises` makes one `RoutineExercise` per distinct station `exerciseID` (runs excluded), in first-appearance order, with `sets 1`, `targetRPE 8`, `restSeconds 60` and no superset.
  - `repsMin == repsMax`: for a timed exercise, 60 s; for a reps exercise, `min(target reps, 30)` when the target is reps, else 15.

- [ ] **Step 1: Write the failing tests.**
  - `adoptedMixedDayCarriesFallbackStations`: Hyrox adopted with `fullGym` → `course-stations` has 4 fallback exercises [ski-erg, sled-push, rowing-machine, wall-ball], each `sets == 1`. Wall-ball has `repsMin == repsMax == 30` (`min(100, 30)`), and the timed ones have 60 s.
  - `circuitIsNeverSubstituted`: Hyrox adopted with `.bodyweight` → the circuit equals the template's, while fallback exercises may change.
- [ ] **Step 2: Run, expect FAIL.** `swift test --package-path Packages/PulseFeatures --filter ProgramAdopter`
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run, expect PASS** (the existing Hyrox adoption test at line 95 too).
- [ ] **Step 5: Commit** `Hyrox mixed day: adoption keeps the circuit and adds fallback stations`

### Task 7: Adjustments — only the red-day advice touches a mixed day

**Files:**
- Modify:
  - `Packages/PulseRecoveryEngine/Sources/PulseRecoveryEngine/Adjustments/SessionAdjuster.swift`, `DeloadAdjuster.swift` and `BlockAdjuster.swift`;
  - `Packages/PulseFeatures/Sources/PulseServices/Pain/PainAdjuster.swift`;
  - `Packages/PulseFeatures/Sources/PulseServices/Today/TodaySession.swift` (`title`).
- Test:
  - `Packages/PulseRecoveryEngine/Tests/…/SessionAdjusterTests.swift` (existing suite);
  - `Packages/PulseFeatures/Tests/PulseServicesTests/TodaySessionTests.swift` (or the existing Today session suite).

**Interfaces:**
- Consumes: `RoutineDay.isMixed` (Task 1).
- Produces:
  - `SessionAdjuster.adjust` on a mixed day returns `AdjustedSession(day: day)` for `optimal`, `normal` and `moderateFatigue`, and the existing `.replaceWithMobility` advice for `overreached`.
  - `DeloadAdjuster.apply`, `BlockAdjuster.intensify` and `PainAdjuster.adjust` return the day unchanged with no adjustment.
  - `TodaySession.title` is `day.name` for a mixed day, never « décharge » or « volume allégé ».
  - `IllnessReturn` only acts inside the live strength session, so it needs no change. Check that no Today text claims it for a mixed day.

- [ ] **Step 1: Write the failing tests.**
  - `mixedDayIsNotFineTuned`: each of `normal` and `moderateFatigue` gives no adjustment and an unchanged day.
  - `mixedDayGetsTheRedDayAdvice`: `overreached` gives `[.replaceWithMobility]`.
  - `deloadAndIntensificationLeaveAMixedDay`.
  - `painLeavesAMixedDay`.
  - In TodaySession: under a deload week and a `moderateFatigue` score, `status == .planned`, `activeDay == originalDay`, `isLightened == false` and `title == day.name`.
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement the early returns.**
- [ ] **Step 4: Run PulseRecoveryEngine and PulseFeatures (`--filter "Adjuster|TodaySession"`), expect PASS.**
- [ ] **Step 5: Commit** `Hyrox mixed day: only the red-day advice applies to a mixed day`

### Task 8: Health — an indoor cross-training recorder

**Files:**
- Modify: `Packages/PulseHealth/Sources/PulseHealth/HealthKitRunRecorder.swift`
- Test: `Packages/PulseHealth/Tests/PulseHealthTests/WorkoutRecordingKindTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public enum WorkoutRecordingKind: Sendable { case outdoorRun, indoorCrossTraining
      public var activityType: HKWorkoutActivityType   // .running | .crossTraining
      public var locationType: HKWorkoutSessionLocationType   // .outdoor | .indoor
  }
  public init(store: HKHealthStore = HKHealthStore(), kind: WorkoutRecordingKind = .outdoorRun)
  ```
  Both configuration sites (live start and the `save` fallback) use `kind`. With an empty `route`, no route builder is created (check the existing code path). `recoverActiveSession` only accepts a recovered session whose activity type matches `kind`. The type keeps conforming to `RunWorkoutRecording`, and `RunWorkoutEntry` is reused (`distanceMeters` = run metres, `route` empty).

- [ ] **Step 1: Write the failing test** `kindsMapToHealthKitTypes`.
- [ ] **Step 2: Run, expect FAIL.** `swift test --package-path Packages/PulseHealth --filter WorkoutRecordingKind`
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the PulseHealth suite, expect PASS.**
- [ ] **Step 5: Commit** `Hyrox mixed day: indoor cross-training workout recorder`

### Task 9: Service — `MixedSessionService` and the recap builder

**Files:**
- Create:
  - `Packages/PulseFeatures/Sources/PulseServices/Mixed/MixedSessionService.swift`, with `+Flow.swift`, `+Finish.swift` and `+Recovery.swift` extensions (split to stay under 400 lines);
  - `MixedSnapshot.swift`, `MixedRecap.swift` and `MixedActivityControlling.swift`;
  - `MixedText.swift`: spoken step names and activity strings, in `PulseServices`' catalog.
- Modify:
  - `Packages/PulseFeatures/Sources/PulseServices/Analytics/AnalyticsEvent+Catalog.swift`;
  - `docs/analytics.md`.
- Test:
  - `Packages/PulseFeatures/Tests/PulseServicesTests/MixedSessionServiceTests.swift`;
  - `MixedRecapTests.swift`;
  - an in-memory `MixedDraftStore` and a `StubMixedActivityController` in `PulseTestSupport`.

**Interfaces:**
- Consumes:
  - Tasks 1–2 and Task 8 (through `RunWorkoutRecording`);
  - `RunAnnouncing`, `RunPreferencesStore.announcesKilometres`, `WorkoutRepository`, `ExerciseDirectory` (for names), `AnalyticsTracking`;
  - `SessionLaunch` (`title`, `day`, `programID`).
- Produces:
  ```swift
  public struct MixedActivityState: Sendable, Equatable, Codable {
      public var sessionID: UUID; public var title: String
      public var stepTitle: String; public var stepDetail: String     // « Course », « 1 km » / « SkiErg », « 1000 m · 102 kg »
      public var stepNumber: Int; public var stepCount: Int
      public var nextTitle: String?
      public var totalTimerStart: Date?; public var stepTimerStart: Date?   // nil when paused
      public var frozenTotalSeconds: Int; public var frozenStepSeconds: Int
      public var isPaused: Bool; public var staleDate: Date?
  }
  public protocol MixedActivityControlling: Sendable {
      func start(_ state: MixedActivityState) async; func update(_ state: MixedActivityState) async
      func end() async; func endAll() async
  }
  public struct MixedSnapshot: Sendable, Equatable { public var draft: MixedDraft; public var progress: MixedProgress
      public var canUndo: Bool }   // true for 5 s after the last advance
  public enum MixedControl: Sendable { case advance, pause, resume }
  public actor MixedSessionService {
      public static let undoWindow: TimeInterval = 5
      public init(recorder: any RunWorkoutRecording, announcer: any RunAnnouncing, activity: any MixedActivityControlling,
                  drafts: any MixedDraftStore, workouts: any WorkoutRepository, preferences: any RunPreferencesStore,
                  stepName: @escaping @Sendable (String) -> String, analytics: any AnalyticsTracking = NoAnalytics(),
                  now: @escaping @Sendable () -> Date)
      public func snapshots() -> AsyncStream<MixedSnapshot>
      public func current() -> MixedSnapshot?
      public func lastLoads(routineDayID: UUID) async -> [Int: Double]   // step index → kg, from the last completed session
      public func start(_ launch: SessionLaunch, circuit: MixedCircuit) async throws   // throws if a draft exists
      public func advance() async            // ignored by the 2 s guard; ends the session after the last step
      public func undo() async               // only within undoWindow
      public func pause() async; public func resume() async
      public func handle(_ control: MixedControl) async
      public func stop(saving: Bool) async   // « Arrêter »: save the completed steps or discard
      public func recoveryOffer() async -> MixedDraft?
      public func reattach() async -> Bool
      public func saveInterrupted() async; public func discardInterrupted() async
      public func completeRecap(sessionID: UUID, rpe: Double?, note: String?) async
  }
  public struct MixedRecapRow: Sendable, Equatable {
      public var position: MixedStepPosition; public var seconds: Double; public var deltaSeconds: Double?   // nil without a reference
  }
  public struct MixedRecap: Sendable, Equatable {
      public var totalSeconds: Double; public var runSeconds: Double; public var stationSeconds: Double
      public var rows: [MixedRecapRow]; public var totalDeltaSeconds: Double?
      public static func make(session: WorkoutSession, circuit: MixedCircuit, previous: WorkoutSession?) -> MixedRecap
  }
  ```
  Saving builds `WorkoutSession(kind: .strength, source: .pulse, status: .completed, programID, routineDayID, title, durationMinutes: total/60, healthKitUUID)` plus one `WorkoutSet` per split:
  - `order` = sequence index;
  - `.content(id: exerciseID)` and the localized name;
  - `.working`;
  - `durationSeconds` = rounded split;
  - `distanceMeters` = metres target, `actualReps` = reps target, `actualWeightKg` = load;
  - `completedAt` = the step end's wall date.
  
  The previous session is the most recent completed `WorkoutSession` with the same `routineDayID`. Rows are matched by `order`. Analytics:
  - `mixed-session-started`: `steps` with the existing count buckets;
  - `mixed-session-finished`: `result` = `completed` or `stopped`.
  
  These names follow the existing kebab-case convention and replace the spec's snake_case.

- [ ] **Step 1: Write the failing tests** (fake clock, stub recorder, stub announcer, stub activity, in-memory stores)
  - `startWritesADraftAndStartsHealthAndActivity`.
  - `startRefusesWhileADraftExists`.
  - `advanceRecordsTheSplitAndAnnouncesTheNextStep`: the announcer receives `stepName("running") + ", 1 kilomètre"`-style text only when `announcesKilometres` is on.
  - `aSecondAdvanceWithinTwoSecondsIsIgnored`.
  - `undoAfterFiveSecondsIsIgnored`.
  - `lastAdvanceSavesTheSessionWithOneSetPerStep`, checking `durationSeconds`, `distanceMeters`, `actualReps`, `actualWeightKg` and `order`.
  - `stopSavingKeepsOnlyCompletedSteps`.
  - `stopDiscardingSavesNothing`.
  - `reattachResumesOnTheSameStep`.
  - `healthFailureStillSavesTheSession`.
  - `lastLoadsComeFromThePreviousSessionOfTheSameDay`.
  - `MixedRecap`:
    - `deltasCompareByPosition`;
    - `firstSessionHasNoDeltas`;
    - `stoppedPreviousSessionComparesOnlyCommonSteps`.
- [ ] **Step 2: Run, expect FAIL.** `swift test --package-path Packages/PulseFeatures --filter "MixedSession|MixedRecap"`
- [ ] **Step 3: Implement the service.** Follow `RunSessionService`:
  - a keep-alive tick every 1 s while running, so the draft is saved on every advance and every 10 s;
  - the activity is updated on every advance, pause and resume, and every 15 s;
  - `staleDate` follows the run rule.
- [ ] **Step 4: Run, expect PASS.** Then run the whole PulseFeatures suite and expect PASS.
- [ ] **Step 5: Add the analytics rows to `docs/analytics.md`.**
- [ ] **Step 6: Commit** `Hyrox mixed day: session service, recap and analytics`

### Task 10: Live Activity — attributes, intents, controller and widget

**Files:**
- Create:
  - `Packages/PulseLiveActivity/Sources/PulseLiveActivity/PulseMixedAttributes.swift`
  - `Packages/PulseLiveActivity/Sources/PulseLiveActivity/MixedIntents.swift`
  - `Pulse/LiveActivity/MixedActivityController.swift`
  - `PulseWidgets/MixedLiveActivity.swift`
  - `PulseWidgets/MixedLiveActivityViews.swift`
- Modify: `PulseWidgets/PulseWidgetsBundle.swift`, and the widget string catalog for the new strings.

**Interfaces:**
- Consumes: Task 9 `MixedActivityState`, `MixedControl`.
- Produces:
  - `PulseMixedAttributes.ContentState` mirrors `MixedActivityState` (flattened, no domain dependency, as `PulseRunAttributes` does).
  - `MixedIntentBridge.handler: (@Sendable (MixedControl) async -> Void)?`, with `MixedControl` redeclared in the package as `String` raw values `advance` / `pause` / `resume`. The app maps it.
  - Three intents: `MixedAdvanceIntent` (« Étape suivante »), `MixedPauseIntent` and `MixedResumeIntent`.
  - `MixedActivityController: MixedActivityControlling` on ActivityKit, modelled on `RunActivityController`.
  - The views (lock screen, Dynamic Island expanded, compact, minimal):
    - the step title and detail;
    - the step timer, with the system timer from `stepTimerStart`;
    - the total;
    - « Ensuite : … »;
    - the advance button (hidden while paused) and pause/resume.
- [ ] **Step 1: Implement the package types and the controller.**
- [ ] **Step 2: Implement the widget views, in the argentique style of `RunLiveActivityViews`.**
- [ ] **Step 3: Run `make lint` and `make build-app`, expect success.**
- [ ] **Step 4: Commit** `Hyrox mixed day: Live Activity with a next-step button`

### Task 11: Feature — `MixedSessionFeature` (start, running, recap)

**Files:**
- Create the target `MixedSessionFeature` in `Packages/PulseFeatures/Package.swift`:
  - dependencies `PulseServices`, designSystem, domain, content; `resources: [.process("Resources")]`; Swift 6 mode;
  - a test target `MixedSessionFeatureTests`.
- Create, in `Sources/MixedSessionFeature/`:
  - `MixedCoordinator.swift`: `prepare(_ launch: SessionLaunch)`, `resume()`, `current`, `errorMessage`;
  - `MixedModel.swift`: phases `start`, `running` and `recap`;
  - `MixedText.swift`;
  - `Views/MixedStartView.swift`, `Views/MixedRunningView.swift`, `Views/MixedRecapView.swift`, `Views/MixedFlowView.swift`;
  - `Resources/Localizable.xcstrings`.
- Test: `Packages/PulseFeatures/Tests/MixedSessionFeatureTests/MixedModelTests.swift`

**Interfaces:**
- Consumes: Task 9 service API, `MixedRecap`.
- Produces: `MixedCoordinator` (`@MainActor @Observable`), `MixedFlowView(coordinator:)`.
- Screens, per spec « Session flow »:
  - **Start screen:** step list round by round; a load cell on weighted stations, prefilled by `lastLoads` and editable with the existing numeric keypad; the total run distance; « Démarrer ».
  - **Running screen:**
    - the total in large type, refreshed with `TimelineView(.periodic(by: 1))` from `startedAt`;
    - the current step (name, target, load, own time) and « Ensuite : … »;
    - « Tour n/N »;
    - a full-width « Étape suivante » button (« Terminer » on the last step), with a `PulseHaptics` validation on each advance;
    - an « Annuler » chip while `canUndo`;
    - pause;
    - « Arrêter » behind a confirmation: « Enregistrer » / « Supprimer » / « Continuer ».
  - **Recap:** total, run and station times; one row per step with its split and a signed difference (« −0:12 » / « +0:08 », plus colour); RPE picker and note (reuse the run recap's components); « Terminer ».
- [ ] **Step 1: Write the failing tests.**
  - `startPhaseShowsPrefilledLoads`.
  - `advanceButtonReadsTerminerOnTheLastStep`.
  - `undoChipFollowsCanUndo`.
  - `deltaTextIsSignedAndRounded`: −12.4 s → « −0:12 » and +8 s → « +0:08 »; nil gives no text.
  - Check `AppLanguage.inEnglish` for one string.
- [ ] **Step 2: Run, expect FAIL.** `swift test --package-path Packages/PulseFeatures --filter MixedModel`
- [ ] **Step 3: Implement the model, the text and the views.**
- [ ] **Step 4: Run the tests and expect PASS.** Then run `make lint` and expect success.
- [ ] **Step 5: Commit** `Hyrox mixed day: start, running and recap screens`

### Task 12: App wiring — dependencies, routing, mutual exclusion, resume and recovery

**Files:**
- Modify:
  - `Pulse/AppDependencies.swift` and its `+Run`/`+Environments` siblings (add a `+Mixed` file if one gets long): a second `HealthKitRunRecorder(kind: .indoorCrossTraining)`, `SwiftDataMixedDraftStore`, `MixedActivityController`, `MixedSessionService`;
  - `Pulse/Root/AppRootModel.swift`: create `MixedCoordinator`; wire `MixedIntentBridge.handler`;
  - `Pulse/Root/MainTabView.swift`: routing, the resume bar, the full-screen cover and the error alert;
  - `Pulse/Root/ResumeSessionBar.swift` (or a new `ResumeMixedBar`);
  - `Packages/PulseFeatures/Sources/RunFeature/RunCoordinator.swift` and `LiveSessionCoordinator`: the exclusion checks.
- Test: `PulseTests` only builds (no simulator); the logic stays in the package tests.

**Interfaces:**
- Consumes: Tasks 9–11.
- Behaviour:
  - `MainTabView.start(_ launch:)`: if `launch.day?.mixedCircuit != nil` → `mixed.prepare(launch)`; otherwise unchanged. This single funnel covers Today, Planning and Train.
  - **Exclusion:**
    - a mixed start while a run or strength session is in progress shows the existing kind of error, « Une course est en cours. » / « Une séance est en cours. »;
    - a run or strength start while a mixed session is in progress shows « Une séance Hyrox est en cours. »;
    - pass `mixed.current != nil` into the existing « strength in progress » checks.
  - **At launch:** `mixed.recoveryOffer()` → reattach or show save/discard, like the run.
  - The mixed resume bar shows the step and total, and tapping it reopens the flow.
  - « Séance du jour » (`startPendingSession`) reopens a mixed session in progress.
- [ ] **Step 1: Implement.**
- [ ] **Step 2: Run `make lint`, `make build-app` and `make build-release`, expect success.**
- [ ] **Step 3: Commit** `Hyrox mixed day: app routing, exclusion, resume and recovery`

### Task 13: History, session detail and Train summaries

**Files:**
- Modify:
  - `Packages/PulseFeatures/Sources/TrainFeature/` (`SessionDetailModel.swift` and its view; `TrainModel.swift` `summaries(of:)`);
  - `Packages/PulseDomain/Sources/PulseDomain/Training/MixedCircuit.swift` (`estimatedMinutes`).
- Test: `Packages/PulseFeatures/Tests/TrainFeatureTests/SessionDetailModelTests.swift` and `TrainModelTests.swift`; `MixedCircuitTests`.

**Interfaces:**
- Consumes: Task 9 `MixedRecap`; the program repository to read the routine day.
- Produces:
  - `MixedCircuit.estimatedMinutes: Int` = run metres / 1000 × 6 + stations × 4, rounded.
  - The Train summary of a mixed day shows the step count as « 16 étapes » and `estimatedMinutes`.
  - `SessionDetailModel` detects a mixed session (its `routineDayID` resolves to a day with a circuit) and exposes `mixedRecap: MixedRecap?`, with `previous` = the session before it of the same day. The detail view then shows the recap rows instead of the set list.
  - « Modifier » is hidden for a mixed session in this lot. File a GitHub issue « Modifier une séance Hyrox (temps par étape) » at the end.
- [ ] **Step 1: Write the failing tests.**
  - `estimatedMinutesForTheSimulation`: 8 km and 8 stations → 80.
  - `trainSummaryOfAMixedDayCountsSteps`.
  - `detailOfAMixedSessionShowsItsRecap`.
  - `detailOfAStrengthSessionIsUnchanged`.
- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the PulseFeatures suite and `make lint`, expect PASS.**
- [ ] **Step 5: Commit** `Hyrox mixed day: History detail and Train summary`

### Task 14: Final verification, PR and TestFlight

- [ ] **Step 1: Run every package suite, then the builds.** Run `make test-packages`, `make lint`, `make build-app` and `make build-release`; every command must exit 0. If `aYearOfSessionsIsFast` fails under load, rerun it alone.
- [ ] **Step 2: Push and open the PR.** `git push origin hyrox-mixed-day`, then open the PR « Hyrox : jour mixte course + stations au chrono continu » with:
  - what changed and why, linked to #307;
  - **Manual steps for the maintainer:** deploy `CD_mixedCircuit` on `CD_StoredRoutineDay` (schema V22) to CloudKit production before submitting; #264 is still open;
  - **To check on iPhone:**
    - a full simulation with the phone locked, advancing from the Live Activity;
    - killing the app mid-session and reopening it;
    - the heart rate and the workout in Health;
    - the recap differences on a second session;
    - adopting Hyrox again to get the new days.
- [ ] **Step 3: Upload to TestFlight.** Archive and upload following the TestFlight memory and the AGENTS.md Releases section. Confirm the version in both Info.plists first.
- [ ] **Step 4: File the follow-up issue from Task 13.**
- [ ] **Step 5: Do not merge without Mathéo's go.**
