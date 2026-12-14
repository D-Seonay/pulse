# Edit a past session's times — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the « Modifier la séance » sheet in History correct a finished session's start and end times, with duration, set times, records, stats and the Apple Health workout following.

**Architecture:** `SessionCorrection` (PulseServices) gains `startedAt`/`endedAt`, validation and the rule that rescales set times. `HealthWorkoutExporter` gains a rewrite (delete old workout, write new one). `SessionDetailModel.save` chains them. `SessionCorrectionView` gets a « Horaires » section.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, SwiftPM packages under `Packages/`.

**Spec:** `docs/superpowers/specs/2026-12-14-pulse-session-times-design.md`

## Global Constraints

- Code, comments, tests in English; only user-facing strings in French, each with an `en` translation in the module's `Localizable.xcstrings`.
- No schema change (`startedAt`, `endedAt`, `durationMinutes` already exist).
- Duration rounded to the minute: `(max(0, end − start) / 60).rounded()`, like `ActiveSessionService+Finish`.
- Rejected: end ≤ start → « La fin doit venir après le début. » (en: "The end must come after the start."); end > now → « La fin ne peut pas être dans le futur. » (en: "The end can't be in the future.").
- A failed Health rewrite never fails the correction.
- Never run the simulator or `xcodebuild test`; package tests with `swift test`, app with `xcodebuild build` (Debug and Release).

## Review Focus

- Session with `endedAt == nil` (old/imported) whose times are not touched: saving other fields must not invent an end. → test in Task 1.
- Session crossing midnight (start 23:30, end 00:40 next day): valid, 70 min. → test in Task 1.
- Session never written to Health (`healthKitUUID == nil`, or a Hevy import): changing times must not write a new Health workout for a Hevy session, nor touch Health at all when only the note changed. → tests in Task 2/3.
- Deleting the old Health workout fails: keep the old `healthKitUUID` (no duplicate workout, still deletable later). → test in Task 2.
- Sets without `completedAt` stay without one after rescaling. → test in Task 1.

---

### Task 1: Times in `SessionCorrection`

**Files:**
- Modify: `Packages/PulseFeatures/Sources/PulseServices/Planning/SessionCorrection.swift`
- Test: `Packages/PulseFeatures/Tests/PulseServicesTests/SessionCorrectionTests.swift`

**Interfaces:**
- Produces:
  - `SessionCorrection.startedAt: Date`, `SessionCorrection.endedAt: Date` (init(session:) fills them from the session; `endedAt` falls back to `startedAt + durationMinutes`, else `startedAt`).
  - `SessionCorrection.init(note:overallRPE:sets:removedSetIDs:startedAt:endedAt:)` (times appended after existing params).
  - `func timesProblem(now: Date) -> String?` — nil when valid, else the exact strings in Global Constraints.
  - `func timesChanged(from session: WorkoutSession) -> Bool` — true when start/end differ from what `init(session:)` would produce.
  - `applied(to:loadKind:now:)` unchanged signature; when `timesChanged`, sets `startedAt`, `endedAt`, `durationMinutes` and rescales each set's `completedAt`.
  - `static func rescaled(_ date: Date, from old: DateInterval, to new: DateInterval) -> Date` — linear map, clamped to `[new.start, new.end]`; `old.duration == 0` maps to `new.end`.
- Update the type's doc comment: date and times can now change; the Health workout is rewritten by the caller.

- [ ] **Step 1: Write the failing tests** (fixture: start 2026-11-18T18:00, end 19:00, `now` 2026-11-20T12:00)

```swift
@Test func startsFromTheSessionTimes() {
    let c = SessionCorrection(session: session())
    #expect(c.startedAt == TestClock.date("2026-11-18T18:00") && c.endedAt == TestClock.date("2026-11-18T19:00"))
}
@Test func appliesNewTimesAndDuration() {
    let original = session(); var c = SessionCorrection(session: original)
    c.endedAt = TestClock.date("2026-11-18T19:15")
    let corrected = c.applied(to: original, loadKind: { _ in .external }, now: now)
    #expect(corrected.endedAt == c.endedAt && corrected.durationMinutes == 75 && corrected.updatedAt == now)
}
@Test func rescalesSetTimesIntoTheNewWindow() // sets at 18:30 and 19:00, window → 18:00–18:30: expect 18:15 and 18:30
@Test func setsWithoutATimeStayWithout()       // completedAt nil before → nil after a time change
@Test func untouchedTimesLeaveAMissingEndMissing() // session endedAt nil, change note only: corrected.endedAt == nil, durationMinutes unchanged
@Test func aSessionCanCrossMidnight()           // 23:30 → 00:40 next day: timesProblem == nil, durationMinutes == 70
@Test func rejectsAnEndBeforeTheStart()         // end == start: timesProblem == "La fin doit venir après le début."
@Test func rejectsAnEndInTheFuture()            // end = now + 60: timesProblem == "La fin ne peut pas être dans le futur."
```

Also extend `appliesSetsNoteAndRPEAndRecomputesTonnage`: it already asserts `startedAt` is unchanged — keep it.

- [ ] **Step 2: Run, expect FAIL** — `swift test --package-path Packages/PulseFeatures --filter SessionCorrectionTests` → compile errors on `startedAt`/`timesProblem`.
- [ ] **Step 3: Implement** the Interfaces above. Strings via `String(localized:bundle: .module)`; add both strings with `en` to `Packages/PulseFeatures/Sources/PulseServices/Resources/Localizable.xcstrings`.
- [ ] **Step 4: Run, expect PASS** — same command, all tests green.
- [ ] **Step 5: Commit** — `git commit -m "Session correction: start and end times, rescaled set times"`

### Task 2: Rewrite the Apple Health workout

**Files:**
- Modify: `Packages/PulseFeatures/Sources/PulseServices/Health/HealthWorkoutExporter.swift`
- Modify: `Packages/PulseDomain/Sources/PulseDomain/Health/WorkoutHealthWriting.swift` (stub: `failsOnDelete: Bool = false` init param; `deleteWorkout` throws when set, and does not record the id)
- Test: `Packages/PulseFeatures/Tests/PulseServicesTests/HealthWorkoutExporterTests.swift`

**Interfaces:**
- Consumes: existing `export(_:)`, `isExportable(_:)`.
- Produces: `public func rewriteWorkout(of session: WorkoutSession) async -> WorkoutSession` — for a session that has a `healthKitUUID`: delete that workout (throwing path, not the swallowing `removeWorkout(id:)`); on failure log and return the session unchanged; on success clear `healthKitUUID`, save the session to `workouts`, then return `export(cleared)`. Without a `healthKitUUID`, returns the session unchanged (no write: a session never written stays unwritten).

- [ ] **Step 1: Failing tests**

```swift
@Test func rewritingDeletesTheOldWorkoutAndWritesTheNewTimes() // session with healthKitUUID = old, endedAt moved to 09:30:
    // writer.deleted == [old]; one saved entry with end 09:30; returned and stored healthKitUUID == new id != old
@Test func rewritingKeepsTheOldWorkoutWhenDeletionFails()     // StubWorkoutHealthWriter(failsOnDelete: true):
    // writer.saved.isEmpty; stored healthKitUUID == old
@Test func rewritingASessionNeverWrittenWritesNothing()       // healthKitUUID nil: writer.saved.isEmpty && writer.deleted.isEmpty
```

- [ ] **Step 2: Run, expect FAIL** — `swift test --package-path Packages/PulseFeatures --filter HealthWorkoutExporterTests`
- [ ] **Step 3: Implement** `rewriteWorkout(of:)` and the stub flag.
- [ ] **Step 4: Run, expect PASS** — same command, plus `swift test --package-path Packages/PulseDomain` stays green.
- [ ] **Step 5: Commit** — `git commit -m "Health export: rewrite a session's workout after its times change"`

### Task 3: Save times from the session detail

**Files:**
- Modify: `Packages/PulseFeatures/Sources/TrainFeature/History/SessionDetailModel.swift`
- Test: `Packages/PulseFeatures/Tests/TrainFeatureTests/SessionDetailModelTests.swift`

**Interfaces:**
- Consumes: Task 1 (`timesProblem`, `timesChanged`, `applied`), Task 2 (`rewriteWorkout(of:)`).
- Produces:
  - `SessionDetailError.invalidTimes` (new case).
  - `public func timesProblem(of correction: SessionCorrection) -> String?` — `correction.timesProblem(now: environment.now())`.
  - `save(_:)`: throws `.invalidTimes` when `timesProblem` is non-nil (before any write); after saving and recomputing records, when `correction.timesChanged(from: fresh)` and `environment.activeSession.health` exists, `_ = await health.rewriteWorkout(of: corrected)`; then `load()`.

- [ ] **Step 1: Failing tests** (use `TrainFixture`, `TrainClock`; fixture `now` must be after the session)

```swift
@MainActor @Test func correctionSavesNewTimesAndDuration()        // end moved +15 min: saved.endedAt, saved.durationMinutes == 75, model.session reloaded
@MainActor @Test func correctionWithInvalidTimesWritesNothing()   // end before start: throws SessionDetailError.invalidTimes; stored session unchanged
@MainActor @Test func correctionOfTimesRewritesTheAppleHealthWorkout() // StubWorkoutHealthWriter, session with healthKitUUID: writer.deleted == [old], one new saved entry
@MainActor @Test func correctionWithoutTimeChangeLeavesAppleHealthAlone() // note change only: writer.deleted.isEmpty && writer.saved.isEmpty
```

- [ ] **Step 2: Run, expect FAIL** — `swift test --package-path Packages/PulseFeatures --filter SessionDetailModelTests`
- [ ] **Step 3: Implement** the Interfaces above.
- [ ] **Step 4: Run, expect PASS** — same command.
- [ ] **Step 5: Commit** — `git commit -m "Session detail: save corrected times and rewrite the Health workout"`

### Task 4: « Horaires » section in the sheet

**Files:**
- Modify: `Packages/PulseFeatures/Sources/TrainFeature/History/SessionCorrectionView.swift`
- Modify: `Packages/PulseFeatures/Sources/TrainFeature/History/SessionDetailView.swift:65` (pass `validate: model.timesProblem(of:)`)
- Modify: `Packages/PulseFeatures/Sources/TrainFeature/History/HistoryPreviewSupport.swift:76` (pass `validate: { _ in nil }`)
- Modify: `Packages/PulseFeatures/Sources/TrainFeature/Resources/Localizable.xcstrings`
- Modify: `Packages/PulseFeatures/Sources/TrainFeature/TrainIdentifiers.swift` (`sessionCorrectionStart`, `sessionCorrectionEnd`)

**Interfaces:**
- Consumes: `SessionDetailModel.timesProblem(of:)`, `SessionCorrection.startedAt/endedAt`.
- Produces: `SessionCorrectionView.init(correction:blocks:validate:onSave:)` with `validate: (SessionCorrection) -> String?`.

Layout: first section (after the error section), header « Horaires » (en "Times"): `DatePicker("Début", selection: $correction.startedAt, in: ...Date.now)` with `.date` + `.hourAndMinute`; same for « Fin » (en "Start"/"End"); a row « Durée » (en "Duration") showing `PulseFormat.duration(minutes:)` of the rounded minutes, or « — » when end ≤ start. When `validate(correction)` is non-nil, show it as the section footer in `PulsePalette.bad` and disable « Enregistrer ». Update the file's doc comment (times can be corrected).

- [ ] **Step 1: Build** — `swift build --package-path Packages/PulseFeatures` → succeeds.
- [ ] **Step 2: Full package tests** — `swift test --package-path Packages/PulseFeatures` → all green (rerun once at lower load if only `aYearOfSessionsIsFast` fails).
- [ ] **Step 3: Lint** — `make lint` → no violations.
- [ ] **Step 4: App builds** — `xcodebuild build -scheme Pulse -destination 'generic/platform=iOS' -configuration Debug -quiet` and the same with `-configuration Release` → both exit 0.
- [ ] **Step 5: Commit** — `git commit -m "Session correction sheet: Times section with start, end and duration"`
