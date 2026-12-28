# Hyrox mixed day — design

Date: 2026-12-26 · Size: project · Issue: #307 (second half) · Follows `2026-12-14-pulse-programme-hyrox-design.md` (approach B)

## Intent

A Hyrox race chains 8 × (1 km run + 1 station). What people train for is the « compromised run »: running on legs already loaded by a station, and the transitions between run and station. Pulse's Hyrox program (shipped 2026-12-14) only offers separate run days and a station circuit, with stations timed as ordinary sets typed in after the fact.

This lot adds a **mixed day**: one session that chains run → station → run…, driven by **one continuous stopwatch** with a big « Étape suivante » button. Each step keeps its own split automatically, and the recap compares every split with the last time. It is aimed at Pulse users preparing a Hyrox: they are the audience the Hyrox program was built to attract. Mathéo does not do Hyrox himself.

Mathéo chose this lot on 2026-12-26 over the issue's « wait for usage data » condition. He picked the continuous stopwatch (approach A below) over logging runs as sets in the existing live session.

## Goals

- A mixed day can sit in a program like any other day. It shows on Today and in Planning and starts from the session card.
- The mixed-day screen has:
  - a total time;
  - the current step (« Course 3/8 · 1 km », « Traîneau poussé · 50 m · 102 kg ») and the next one;
  - the current step's own time;
  - one large button that ends the step and starts the next one.
- The run can be advanced **without unlocking the phone**, with a button on the Live Activity (lock screen and Dynamic Island). The user is running with the phone in a pocket or an armband.
- The stopwatch survives the app being backgrounded, killed or crashing, like a GPS run does today.
- Recap:
  - total time, run time (sum of run steps), station time;
  - the split of every step, each with its difference from the last completed session of the same day;
  - overall RPE and a note.
- The finished session appears in History, counts in training load, and is written to Apple Health as one workout with heart rate.
- The Hyrox program gets mixed days in its content (see Content).

## Non-goals

- **GPS.** Hyrox is run indoors and training is often on a treadmill. A run step is a declared 1 km (or whatever the step says), ended by the tap. No location permission is asked.
- **Building or editing mixed days in the routine editor.** In this lot, mixed days come only from the bundled Hyrox template. In the routine editor, a mixed day can be renamed, moved or deleted, and its loads are changed on the mixed-day start screen. Building one by hand is a later lot.
- **Stations in metres inside the ordinary live session.** The strength live session keeps durations. Metres exist only as targets of mixed-day steps.
- Apple Watch, separate « Roxzone » (transition) timing, race-day pacing plans, leaderboards and official Hyrox divisions or standards.
- Changing the existing `stations` circuit day or the strength live session.

## Anti-goals (failure even if it technically works)

- A wrong or lost split: a step ended twice by a double tap, time counted during a pause, a session lost after a crash.
- An older app version on another device that syncs a mixed day and corrupts it, or crashes.
- Breaking programs already adopted, including Hyrox programs adopted before this lot.
- A screen that needs fine taps while out of breath: every in-session action must be reachable with a thumb, at a glance.

## Approaches

- **A. Continuous stopwatch, new screen (chosen by Mathéo).** It gets a dedicated session service and screen, close to the GPS run flow: the clock comes from `startedAt` and the pauses, with a draft, recovery and a Live Activity. It is faithful to a race and usable with the phone in a pocket, but it is a new flow to wire: launch, Live Activity, Health, History.
- **B. Inside the existing strength live session.** The run becomes an exercise of 1 km and splits are typed with the keypad between stations. It is far less work, but typing a time mid-effort does not work, and there is no continuous clock.
- **C. Reuse the guided-interval run engine.** A `.meters` block already ends only on a tap (« Bloc suivant »). The steps would be interval blocks and the session would be saved as a run. Rejected: it would be saved as `kind: .run` with no station sets, so stations would have no exercise, load or history. The run flow is also built around GPS (location, route, km splits) and its recap. We borrow its patterns (`RunClock`, draft, `IntervalTimeline`-style pure progress, tap-to-skip), not the engine.

## Decisions

### Data model

- **No new `SessionKind`, no new `RoutineDayKind`.** A mixed day is a routine day of kind `.strength` that carries a `mixedCircuit` value, and a finished mixed session is a `WorkoutSession` of kind `.strength`. Why:
  - Unknown kind raw values are read back as `.strength` (`CodableColumn.stored`). An older version would therefore misread a new kind anyway.
  - A new kind would touch 14 exhaustive switches and about 94 `kind ==` checks.
  - This way, an older app version sees a normal strength day whose exercises are the stations (see fallback below) and a normal strength session in History.
- **`MixedCircuit`** (PulseDomain, `Codable`, stored as JSON like `runIntervals`):
  - `rounds: Int` (1–8): the step list is repeated this many times.
  - `steps: [MixedStep]` (2–16 per round). Each `MixedStep` has:
    - `exercise: ExerciseReference`;
    - `target`: `.meters(Double)`, `.reps(Int)` or `.seconds(Int)`;
    - `loadKg: Double?`, only for external-load exercises.
  - Helpers: the flattened step sequence (round × step), and the « run » vs « station » role read from the exercise (the new `running` exercise = run).
- **`RoutineDay.mixedCircuit: MixedCircuit?`**, persisted as `StoredRoutineDay.mixedCircuit: Data?`. This is a **new synced field `CD_mixedCircuit` on `CD_StoredRoutineDay`**, so it needs a schema bump (V22, lightweight) and the CloudKit production deploy by hand. Per AGENTS.md this needs Mathéo's explicit yes: approving this design counts as that yes, and the PR lists the field.
- **Fallback for older versions:** when a mixed day is created, its `exercises` list is filled with one `RoutineExercise` per distinct station (1 set, target in reps or seconds as the current rules allow). An older app then shows a plausible strength day instead of an empty one. The current app ignores `exercises` when `mixedCircuit` is present.
- **`TemplateDay.mixedCircuit`** in the template JSON, with `kind: "strength"` and an empty `exercises` (the adopter builds the fallback). `ProgramAdopter` copies the circuit **as is, with no equipment or pain substitution** (my call, after the builder check). Swapping « sled push 50 m » for wall balls gives nonsense units. Stations repeat across the circuit and only seven conditioning exercises exist. And a same-pattern swap could turn a SkiErg into a run. Someone preparing a Hyrox trains where the race equipment is. Only the fallback `exercises` list goes through the usual substitution.
- **New content exercise `running`** (« Course » / « Run »):
  - pattern `cardio`, `tracksDuration`, loadKind bodyweight;
  - alternatives `treadmill`, `air-bike`, `rowing-machine`;
  - FR/EN cues and mistakes;
  - follow the « adding an exercise » checklist (counts in tests, `contentVersion` bump, illustration or SF Symbol fallback).
  
  It is a normal library exercise and usable elsewhere.
- **A finished mixed session** is saved as `WorkoutSession(kind: .strength, source: .pulse, programID, routineDayID, title: day name, durationMinutes: moving time, overallRPE, note, healthKitUUID)`, plus **one `WorkoutSet` per completed step**, in order:
  - `exercise` / `exerciseName`;
  - `setType .working`;
  - `durationSeconds` = the step's split;
  - `distanceMeters` = the target metres when the target is metres;
  - `actualReps` = the target reps when the target is reps;
  - `actualWeightKg` = the load;
  - `completedAt` = the step's end.
  
  No schema change on sessions or sets. A session is recognised as mixed by its routine day having a `mixedCircuit`. If the program was since deleted, the fallback is « contains a `running` set and has no set without `durationSeconds` ».
- **Local draft:** a new local (non-synced) model for the in-progress mixed session, like `StoredRunDraft`. It holds the session id, routine day id, circuit snapshot, `startedAt`, pauses, step end times, loads, HealthKit UUID and `updatedAt`. It is part of V22.

### Session flow

- **Launch:** Today, Planning and Train start a mixed day from the same entry points as a strength day. Wherever a strength day would open the live session, it opens the mixed flow when `mixedCircuit != nil`; `TodayPlanner` and the card states stay `.strength`.
  - **Mutual exclusion:** a mixed session refuses to start while a strength or run session is in progress, and the other two refuse while a mixed one runs.
- **Start screen:**
  - the flattened step list, compact, round by round;
  - weighted stations show their load, tappable to change it. The load is prefilled from the last mixed session of that day, else from the template, else empty;
  - the total of run distance;
  - one « Démarrer » button.
  
  Loads are only edited here, never during the run.
- **Running screen:**
  - total time (large);
  - the current step: name, target, load, its own time;
  - « Ensuite : … » for the next step;
  - a round/step indicator (« Tour 3/8 »);
  - the big « Étape suivante » button (the last step reads « Terminer »);
  - a small pause button and an « Arrêter » action behind a confirmation (save what was done, or discard).
- **Tap safety:** a tap ends the step at the tap's time. Taps closer than 2 s to the previous step end are ignored, so a double tap cannot end two steps. After each tap, an « Annuler » chip stays for 5 s. It puts the step back as current, as if the tap never happened.
- **Pause:** pauses are excluded from the total and from the split of the step they fall in. The « next step » button is disabled while paused, as in intervals. Pausing is rare but must be correct: a phone call or a busy machine.
- **Clock:** elapsed time is always computed from `startedAt`, the pauses and the step end times, never accumulated. Do it in a pure function, like `RunClock` and `IntervalTimeline`, so it is unit-tested without a device.
- **Feedback on each step change:**
  - a haptic, using the existing `PulseHaptics`;
  - a spoken announcement of the new step (« Course, 1 kilomètre », « SkiErg, 1000 mètres »), through the existing speech announcer and gated by the existing announcements preference;
  - a Live Activity update.
- **Live Activity:** it shows the current step, the step timer, the total time and the next step, with an « Étape suivante » button (App Intent, like `SessionValidateButton`) and pause/resume. A second tap from the lock screen follows the same 2 s rule.
- **Health:** an `HKWorkoutSession` with `activityType .crossTraining` and `locationType .indoor`, plus a live builder, as in `HealthKitRunRecorder`. This gives the iPhone/Watch heart rate and keeps the app alive in the background. The finished workout has:
  - pause events;
  - a distance sample equal to the sum of the run steps done;
  - `HKMetadataKeyExternalUUID`.
  
  If Health is denied or the session fails, the mixed session still runs and saves without Health, as runs do (`healthWriteDeferred` pattern).
- **Recovery:** on launch, a mixed draft offers to resume (when the HealthKit session reattached) or to save or discard, like `RunSessionService+Recovery`. It also shows in the resume bar.
- **Finish:**
  1. the last tap or « Arrêter → Enregistrer » saves the session, with the steps completed so far;
  2. the recap opens with the RPE picker and the note;
  3. the recap's « vs last time » compares each completed step by position (round, step index) with the most recent completed mixed session of the same `routineDayID`. It shows a difference in seconds, green when faster, as a plain signed value and not a colour alone (accessibility audit #356). On a first session, no comparison is shown;
  4. ending the Live Activity and the Health workout follows the run finish order.

### Recovery and other adjustments (decided by Mathéo, 2026-12-26)

- **A mixed day is never fine-tuned.** Several adjusters act on a strength day's exercise list, which a mixed day does not use, so they all skip a mixed day (`mixedCircuit != nil`) and return it unchanged with no adjustment:
  - the recovery table's `normal` and `moderateFatigue` rows (extra rest, volume cut, RPE cap);
  - the deload;
  - the training block's intensification;
  - pain substitutions;
  - the illness comeback reduction.
  
  The Today card, the « Pourquoi » screen and « Séance d'origine » therefore never claim an adjustment for it.
- **Only the red-day advice applies.** On `overreached`, a mixed day gets the same `.replaceWithMobility` advice as any strength day (« Séance remplacée par 20 min de mobilité ou du repos, au choix »). It concerns the whole day, so it works without touching the circuit. Choosing mobility or rest behaves as it does today; keeping the session opens the mixed flow unchanged.
- Training breaks (« Faire une pause ») and moving or skipping a day work as for any planned day.

### Elsewhere in the app

- **History and session detail:**
  - a mixed session shows as a strength session titled with the day name;
  - its detail shows the steps in order with their splits, the total, run and station times. The generic set list is not used for it;
  - editing a past mixed session (« Modifier ») may edit splits through the existing correction path, or be left out of this lot (builder's call, see below).
- **Per-exercise history stays clean** (my call, after the builder check). Mixed sessions are excluded from `lastSets(for:startedBefore:)` and everything it feeds: progression, « La dernière fois », plateaus and the exercise sheet's trend. Otherwise 100 wall balls or a 4-minute SkiErg would become the next target of the ordinary Stations day, which would change the live session against the non-goals.
  - A session is excluded when its `routineDayID` is one of the current program's mixed days.
  - An orphaned session, whose program was deleted, falls back to the « has a `running` set and every set has `durationSeconds` » test.
  - No new field on sessions.
- **Records, stats, training load:**
  - no new record kind. Run steps produce no reps, so `RecordBook` ignores them; weighted stations may produce `repsAtWeight` records for wall balls, which is acceptable;
  - training load uses minutes × RPE as for any session;
  - strength-only stats will count the session as a strength session. Accepted for this lot.
- **Analytics:** add `mixed_session_started` and `mixed_session_finished` (with step count, completed or stopped) to the existing iOS usage events, and document them in `docs/analytics.md`. Same opt-out as the other events. No free text, no splits.

### Content

- `hyrox.json` gets two mixed days and the station circuit stays as it is:
  1. **« Course + stations »** in the weekly layout, replacing the Friday `intervals` run. It is 4 rounds × (1 km run + 1 station). The station alternates through SkiErg 1000 m, sled push 50 m, rowing 1000 m and wall balls 100 reps across the rounds, so each round is one step pair with a different station. Model it as 1 round of 8 steps.
  2. **« Simulation Hyrox »**: the full race order, 8 × (1 km run + station):
     - SkiErg 1000 m;
     - sled push 50 m;
     - sled pull 50 m;
     - burpee broad jumps 80 m;
     - rowing 1000 m;
     - farmer's carry 200 m;
     - walking lunges 100 m (dumbbell lunge stands in for the sandbag);
     - wall balls 100 reps.
     
     It is a program day **not placed** in the weekly layout (`weekLayout` entry `nil`), started from Train when the user wants a race simulation.
- `TemplateRules` gains the mixed-day rules:
  - `kind` strength with `mixedCircuit` and no exercises;
  - rounds 1–8 and steps 2–16;
  - at least one run step and one station;
  - targets in range: metres 10–5000, reps 1–150, seconds 10–1800;
  - loads only on external-load exercises.
- Programs already adopted do not change: adoption copies the template. Existing Hyrox users get mixed days only by adopting the program again. Accepted; no migration of adopted programs.

## Constraints

- All code, identifiers, comments, tests and commit messages are in English. User-facing text is French source with an English translation in each feature's `Localizable.xcstrings` (`make lint` checks it).
- Schema V22 (lightweight):
  - synced field `CD_mixedCircuit` on `CD_StoredRoutineDay`, plus the new local draft model;
  - update `SchemaFingerprintTests` and the persistence stack lists;
  - CloudKit rules: optional fields, no unique constraints. The production deploy is by hand by Mathéo, and #264 is still open.
- No simulator or device runs from the agent. Verification is `make lint`, the package tests and `xcodebuild build` (Debug and Release); Mathéo tests on his iPhone.
- One branch (`hyrox-mixed-day`), a PR, a TestFlight upload; no merge without Mathéo's go.

## Left to the builder

- Exact layout, typography and motion of the start, running and recap screens, within the existing argentique design system: halftone, single signal colour.
- Whether the Live Activity is a new attributes type or reuses `PulseRunAttributes` with its interval fields. Prefer whatever keeps the widget extension change smallest.
- The exact FR/EN copy, cues and mistakes of the `running` exercise, and its illustration or symbol fallback.
- Whether « Modifier » on a past mixed session is in this lot. If left out, the History detail simply has no edit for mixed sessions, and an issue is filed.
- Wall-ball and sled default loads in the template, if any (an empty load is allowed).
- How the plan is split into lots or commits, and the test list. At minimum, cover the pure clock and progress function (pauses, undo, the double-tap guard, recovery from a draft), template validation, adoption with substitution, the fallback exercises, the recap comparison and persistence round-trip.
