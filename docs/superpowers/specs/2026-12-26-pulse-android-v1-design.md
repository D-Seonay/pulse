# Pulse for Android, V1: design

Date: 26 December 2026
Status: draft for approval
Author: Mathéo Delaunay, written with Claude

This document scopes the first Android version of Pulse. The iOS app (live on the App Store, v1.0.x) stays the reference
for behaviour and wording; `docs/superpowers/specs/2026-10-31-pulse-v1-design.md` (the "iOS spec") is cited as "iOS §x".
Where the code and an older spec disagree, the code is the reference (see `AGENTS.md`).

---

## 1. Intent

Pulse is an iPhone app. Several people around Mathéo train with him but have Android phones, and an Android version
opens Pulse to many more users. The goal is a real Google Play release, held to the same standard as the App Store
version (privacy policy, consent, data export and deletion, accessibility), not a side build passed around as an APK.

**Who it is for.** Strength-training people on Android, first Mathéo's friends. Most of them **wear no tracker**: no
heart-rate variability, no sleep stages. The Android V1 must therefore be fully useful without any health data.

**What they get without a watch.** Pulse already has a three-question morning check-in (sleep, soreness, motivation,
weighted 40 / 35 / 25, `CheckInScorer`) that produces a score the engine uses to adjust the day's session exactly as it
does with measured data. On Android the check-in is **the normal path**, not a fallback. Around it, the value is the
same as on iOS: a fast one-handed logbook, programs that progress by themselves (double progression, plate rounding),
and a session adapted to how you feel, with the reason shown.

**With a watch.** If the user has a tracker that writes to Health Connect, Pulse reads it and switches to the measured
score, as on iOS.

---

## 2. Goals, non-goals, anti-goals

### Goals

- Mathéo's Android-using friends use Pulse for every strength session, instead of notes or another app.
- The app passes Google Play review and is published in production (after the mandatory closed test, §11).
- Logging a set takes under 4 seconds. Killing the app mid-session loses nothing (iOS §5.5).
- The Kotlin engine returns **exactly** the same results as the Swift engine on a shared set of reference cases (§6),
  checked in CI on both sides.
- The app works end to end with no tracker and with Health Connect permission refused.

### Non-goals for the Android V1 (later, out of scope now)

- GPS running, imported runs in the load, planned runs and the anti-interference rules that depend on them.
- Photos, supplements, the evening journal, the Hevy import, share stickers.
- Home-screen widgets, Wear OS.
- Sync or transfer between an iPhone and an Android phone. Each platform keeps its own data; no server.
- Accounts, backend, social, subscription. The Android V1 is free and complete, like iOS.
- Feature parity with iOS. Anything not listed in §5 is out.

### Anti-goals (a failure even if it "works")

- An app that is weaker or confusing without a watch: the check-in must feel designed, not like an error state.
- A score shown without its explanation, or an adjustment the user cannot refuse ("Original session" stays).
- Two engines that silently drift apart: any difference must fail CI.
- A copy of the iOS look that fights Android conventions (back gesture, system navigation, Material components).
- Raw health values (HRV, heart rate) in a notification or on the lock screen.
- Dosage advice of any kind; medical claims.
- Code Mathéo cannot read: small modules, tested, as on iOS.

---

## 3. Constraints

- **Team:** one person, strong in TypeScript, React Native and Flutter, new to Kotlin, helped by AI. Same rule as iOS:
  small modules, testable without an emulator, readable code.
- **Machine:** Mathéo develops on Windows 11. Android Studio, Gradle, unit tests and the emulator all run locally,
  which is the main reason for the Kotlin choice (§4). No Swift toolchain locally: anything Swift runs in CI on macOS.
- **No server.** All data stays on the device. Backup goes through Android's own backup (§8).
- **Same repository.** The Android app lives in `android/` in this repository, so the content and the reference cases
  are shared by path, not copied.
- **English-only repository** (`AGENTS.md` rule 4): code, comments, docs and commit messages in English; only
  user-facing strings are French (source) with English translations.
- **The iOS app must not regress.** The only changes allowed on the Swift side are additive: the reference-case
  generator (§6) and, if needed, making an engine function public for it.

---

## 4. Approaches considered

| Approach | Trade-off | Decision |
| :--- | :--- | :--- |
| **Native Kotlin + Jetpack Compose, engine ported to Kotlin, checked against shared reference cases** | Standard Android tooling; build, test and run locally on Windows. Two engine implementations, kept aligned by reference cases generated from Swift. | **Chosen** by Mathéo. |
| Kotlin + Compose UI, Swift engine compiled with the Swift SDK for Android | One engine. But a young toolchain, a Kotlin-to-Swift bridge, and no Swift on Mathéo's PC: every Android build would depend on CI. | Rejected. |
| Kotlin Multiplatform engine shared with iOS | One engine in the long run, but the live iOS app would have to be rewired onto it. | Rejected: risks what works. |
| Flutter or React Native for both platforms | Mathéo knows them, but the shipped iOS app would be thrown away. | Rejected. |

**Scope** was chosen the same way: "strength core + check-in" (§5) over full parity (months before a first release,
and half the features need a watch) and over a bare logbook with no score (loses what sets Pulse apart).

---

## 5. Features, screen by screen

Four tabs: **Today**, **Train**, **Planning**, **Profile**. Basic stats live in Profile (or a fifth tab if the layout
needs it; builder's call). Behaviour follows the iOS code unless stated otherwise.

### 5.1 First launch

Goal: under 90 seconds to the first adjusted session.

1. **Welcome:** one-sentence promise, three benefits, health disclaimer (not a medical device).
2. **Do you wear a watch or tracker?** "No" goes straight on; the app runs on the check-in. "Yes" shows an explanation
   screen (what is read, why, where it stays) and then the Health Connect permission request. Refusing is fine and
   leads to the check-in path. If Health Connect is missing or outdated on the phone, the screen says so and offers
   the Play Store link, without blocking.
3. **Profile:** sex, birth date, height, weight, training level (sets default increments).
4. **Goals:** training days per week, forced rest days, equipment, sore areas that hide risky movements.
5. **Program:** one of the bundled programs (PPL 3 and 6 days, Upper/Lower, Full Body, Runner strength, Hyrox) or
   "I'll build my own". Pre-selected from the answers, as on iOS. Program days that are runs are shown but not tracked
   (out of scope), so Runner strength and Hyrox keep their strength days only; builder checks how the content marks run
   days and hides them cleanly.
6. **First check-in**, or with Health Connect data a calibration read of 60 days and the first measured score if at
   least 5 usable nights exist (iOS §6.3).

The flow resumes where it was left.

### 5.2 Today

- **Score card:** 0 to 100 with its category (optimal 90+, normal 65 to 89, moderate fatigue 40 to 64, overreaching
  under 40), always named, never colour only.
- **Check-in** (three questions, live score, marked "estimated") whenever fewer than two measured factors exist, which
  for a user without a watch is every day. Check-in and measured scores are exclusive, as on iOS: no hybrid score. An
  estimated score never allows progressive overload.
- **Today's session card:** title, muscles on a small front/back map, estimated duration, set count, "Adjusted" badge,
  "Why?" and "Original session", "Start".
- **Why? screen:** the factors behind the score (check-in answers, or HRV / resting HR / sleep with the 50 / 25 / 25
  weights) and each named adjustment with its reason.
- **Rest day:** rest card with the next session, a mobility suggestion if the score is low.
- **Load (ACWR) gauge:** shown after 28 days of history, from Pulse sessions only.

### 5.3 Train: programs, routines, library

- Bundled programs and custom routines built from the library, reorderable, with sets, rep range, target RPE and rest
  per exercise. Switching program keeps history attached to exercises.
- **Library:** the same exercises as iOS (from the same JSON), filters by muscle and equipment, accent-insensitive
  search, recent first. Exercise page: muscle map, cues, common mistakes, alternatives, history and estimated 1RM, and
  the animated illustration.
- **Custom exercise** with the minimal fields of iOS §5.4.
- Free session and logging a past session.

### 5.4 Live session

As on iOS §5.5, adapted to Android:

- Header with duration, tonnage, sets done / planned. Black screen during the session, large targets (at least 56 dp).
- Set rows: type, previous, weight, reps, optional RPE, validate. Values proposed by the engine in the accent colour.
  Built-in large numeric keypad, not the system keyboard.
- Automatic warm-up sets and plate calculator.
- **Rest timer:** starts on validation, −30 s / +30 s / Skip. Visible in the app and as an **ongoing notification with
  a countdown** and the same actions; vibration and sound at the end, app in the background or screen off. How the end
  is scheduled reliably on Android 14+ is a builder decision with a hard requirement: the end alert must fire within a
  couple of seconds with the screen off (see §12).
- Replace an exercise (three alternatives with the same movement pattern and an equivalent load), add, delete,
  reorder.
- **Persistence:** every validated set is written immediately. If the process dies, "Resume session" appears on the
  next launch with the correct elapsed time.
- Finish goes to the recap; abandoning keeps the sets and marks the session incomplete.

### 5.5 Recap

Duration, tonnage, sets, records beaten, muscles worked, overall RPE slider with its explanation, free note. With
Health Connect write permission, the session is written as a strength-training exercise session.

### 5.6 Planning and streak

Monthly calendar, weekly streak (a week counts when the planned number of sessions is reached), current week list,
past session detail (editable).

### 5.7 Stats (basic)

Weekly volume and tonnage, muscle heat map on the period, attendance (7 days × 16 weeks), records (estimated 1RM on the
big lifts and any exercise with 5+ sessions). Biometric charts only when Health Connect data exists.

### 5.8 Profile, settings, data

- Profile: identity, weight (manual, or from Health Connect), records.
- Settings: Health Connect (status, last read, read again, open Health Connect), engine (on/off, increments), session
  (auto warm-up, default rest, bar and plates, kg or lb), appearance (amber or amethyst ambience), notifications
  (rest end, optional morning check-in reminder), anonymous statistics opt-out (§9).
- **My data:** export everything as JSON and CSV, in the same format as iOS so a future import can read either; delete
  all data with confirmation; links to the privacy policy and licences.

### 5.9 Notifications

Rest end; an optional daily check-in reminder at a time the user picks (replaces "your morning score is ready", which
needs a watch). No marketing notification.

---

## 6. Engine and reference cases

### 6.1 Port

`PulseRecoveryEngine` and the parts of `PulseDomain` it needs are ported to a pure Kotlin module (no Android
dependency, plain JVM unit tests). Scope of the port: what §5 uses, so recovery scoring (check-in, HRV, resting HR,
sleep, sleep debt if the score uses it), session adjustments and deload, load and ACWR, progression (double
progression, plate rounding and calculator, warm-up planner, equivalent load for replacements), records and 1RM. Not
ported: cycle estimation, fitness age, journal tags, run-specific logic, unless the score depends on them (builder
checks `RecoveryCalculator` and its extensions).

### 6.2 Reference cases

- A **generator test in the Swift engine package** runs a list of scenarios through the real Swift engine and compares
  the result with JSON files committed under a shared folder (proposed `shared/engine-cases/`). Each file holds the
  inputs and the expected outputs (score, category, factor details, adjustments, proposed loads).
- The Swift test fails if a committed file no longer matches the engine's output, so the cases cannot go stale. A flag
  (environment variable) rewrites the files; since Swift does not run on Mathéo's PC, CI must also be able to produce
  the regenerated files (as a downloadable artifact) when a Swift change makes them differ.
- The **Kotlin test suite reads the same files** and must match exactly (integers and categories exactly, doubles
  within 1e-9).
- Scenarios: at least every tier and edge case of iOS §6.3 (calibration, spread floor, missing factor, two factors
  missing → check-in), every check-in combination's boundaries, each adjustment category, progression up / hold,
  plate rounding with odd plate sets, deload trigger, ACWR with and without 28 days.
- Any engine change on either side must land with the cases updated and both test suites green.

### 6.3 HRV: RMSSD instead of SDNN

Health Connect exposes HRV as RMSSD (`HeartRateVariabilityRmssdRecord`); Apple Health exposes SDNN. The engine never
compares absolute values: it takes `ln(HRV)` and compares each night with the user's own median and MAD over their
recent nights (`HRVBaseline`). The same formulas therefore apply to RMSSD unchanged. What changes:

- the metric is named in the domain (SDNN or RMSSD), and a baseline never mixes the two;
- the validity range of a value is per metric (today `]0, 300]` ms for SDNN; builder picks a sensible RMSSD range and
  documents it);
- the wording on Why? and in settings says RMSSD.

The reference cases cover the HRV maths with metric-neutral numbers, so both platforms test the same arithmetic.

---

## 7. Health Connect

Health Connect is **optional**. The app requests only what it uses and works fully without any of it.

- **Read:** sleep sessions with stages, HRV (RMSSD), resting heart rate, weight, height. Sleep without stages falls back
  to duration only (iOS §6.1).
- **Write:** strength-training exercise sessions (duration, optional calories), weight when entered manually.
- **Night window and aggregation:** same rules as the iOS `NightAggregator` (bedtime to wake-up, else 0 h to 8 h).
- **Reading strategy:** on each app open and when the check-in screen would show, incremental read (changes token);
  first read of 60 days. No background reading required in V1 (builder may add it if simple). The score never depends
  on background work to exist.
- **Honesty screen:** per data type, last value received, its source app and time, so a user sees whether their watch
  actually feeds Pulse.
- **Play policy:** Health Connect permissions need the health apps declaration in Play Console, a privacy policy that
  covers each type, and the in-app permission rationale screen Health Connect requires.

The first real-world question, as on iOS M1: what do the friends' watches (if any) actually write to Health Connect?
The diagnostic part of the honesty screen answers it and should exist early in the plan.

---

## 8. Data and storage

- **Local database:** Room, with entities mirroring the iOS domain model needed by §5 (profile, user exercises,
  programs and routine days, workout sessions and sets, daily recovery, check-ins, body measurements, personal records,
  a rebuildable Health Connect cache). UUIDs generated on the device, `createdAt` / `updatedAt` / `deletedAt` kept for
  a possible future server, as on iOS.
- **Content** (exercises, illustrations, programs) is read from `Packages/PulseContent/.../Resources/` at build time
  (Gradle copies or points at those files). It is never copied into the database; sets reference exercises by their
  stable content identifier, or a UUID for user exercises. Identifiers must never change (`AGENTS.md`).
- **Backup:** Android Auto Backup of the database and preferences, so a new phone restores everything after sign-in
  to the same Google account. The Health Connect cache and the session in progress are excluded, like on iOS.
  A reinstall-and-restore test is part of the definition of done.
- **Schema changes:** Room migrations with tests from the first change on.

---

## 9. Privacy and analytics

- Everything stays on the phone and in the user's own Android backup. No Pulse server.
- **Privacy policy:** the existing pages (`docs/confidentialite/`, FR and EN) get an Android section covering Health
  Connect, Android backup and analytics. Their URLs must not move.
- **Anonymous usage statistics (decided by Mathéo: yes):** mirror iOS exactly (`docs/analytics.md`): the self-hosted Umami,
  a separate "Pulse Android" website, the same event names, the same never-sent list, opt-out in settings, on by
  default, nothing sent from debug builds. The Play **Data safety** form declares it. Mathéo creates the
  "Pulse Android" website in Umami and gives its id; `docs/analytics.md` gets an Android section.
- **Health disclaimer** in onboarding and settings. No dosage advice.

---

## 10. Design

- Same identity as iOS: deep black, amber aura (amethyst option), white "opal" cards for key metrics, dark cards for the
  rest, tabular figures, the muscle map, the exercise illustrations.
- Built with **Material 3** components and Android patterns (system back, edge-to-edge, bottom navigation, Android
  share sheet), themed with Pulse tokens. Not a pixel copy of iOS glass.
- The design tokens of `PulseDesignSystem` are translated into a Compose theme. The muscle map silhouettes (MIT
  MuscleMap) and the illustration renderer (the stick-figure data in `exercise-illustrations.json`) are ported to
  Compose drawing.
- Accessibility: TalkBack labels on every control, font scaling up to 200 % without clipping on the main screens, AA
  contrast, category always named, reduced motion respected.
- Languages: French (source) and English, from day one. User strings in Android resources; the builder decides whether
  to generate them from the iOS string catalogs for shared texts (engine reasons, categories) so wording stays the same.

---

## 11. Google Play release

- **No Google Play developer account exists yet** (27 December 2026). Creating a personal account (one-time fee) and
  passing identity verification can take several days: it is the first step of the plan, started in parallel with the
  code. An organisation account would skip the closed-test rule below but needs a D-U-N-S number; not worth it for a
  solo publisher.
- **Closed test first:** a personal account created recently must run a closed test with at least 12 testers for 14
  consecutive days before applying for production. Mathéo's friends are the testers; the plan should reach a closed
  test build early.
- Listing in French and English, screenshots, privacy policy link, Data safety form, health apps declaration, content
  rating, target audience (not children).
- Application ID: proposed `fr.seonay.pulse`, matching the iOS bundle identifier. Listing name: "Pulse" if available,
  else a variant decided at listing time.
- Signing with Play App Signing; the upload key kept by Mathéo, never in the repository.
- A release checklist for Android sits next to the iOS one (`docs/app-store/fiche.md` or a sibling file).

---

## 12. Quality, CI, delivery

- **Modules:** a pure Kotlin domain + engine module, a content module, a data module (Room), a Health Connect module
  behind an interface, feature modules, the app module that wires them. Features depend on interfaces, never on Room
  or Health Connect directly (same rule as iOS §9).
- **Tests:** JVM unit tests for domain, engine (reference cases plus their own tests), content loading, persistence
  mapping and export; a few instrumented or Compose UI tests for the critical paths: onboarding without a watch to the
  first adjusted session, a full session with the process killed and resumed, export then delete.
- **Lint:** Android Lint plus a Kotlin formatter/linter (builder picks ktlint or detekt), warnings fail.
- **CI:** a new GitHub Actions job for Android (build, unit tests, lint, release build) and the Swift reference-case
  test in the existing package tests. Per `.github/workflows/ci.yml`, jobs are always started and skipped by an `if`
  when no relevant file changed; a new required check must be added to the `master` branch protection in the same
  pass, and the existing job names must not change.
- **Minimum Android version:** proposed API 28 (Android 9), the lowest Health Connect supports; target the latest API.
- **Device testing:** emulator for development. Mathéo has an **old Android phone**; its Android version decides what
  it can test (Health Connect needs Android 9 or later; if the phone is older, the minimum stays API 28 and that phone
  is not a target). It covers everyday use, kill-and-resume and backup/restore. The rest-timer alert on Android 14+ with
  the screen off, and what real watches write to Health Connect, are checked on the testers' recent phones, so the plan
  gives testers a diagnostic build and a timer test early.
- **Definition of done:** the three UI paths pass; the reference cases match on both platforms; a tester uses the app
  for 14 days without data loss or crash; backup and restore on a new phone works; the app is published in production
  on Google Play.

---

## 13. Risks

| Risk | Mitigation |
| :--- | :--- |
| Rest-timer end alert late or missing on some phones (exact alarm restrictions, battery savers). | Decide the mechanism early, test on a real phone and on Android 14+ with the screen off; document fallbacks. |
| The two engines drift. | Reference cases generated from Swift, required on both sides in CI. |
| Closed-test requirement delays production by at least two weeks. | Ship a closed-test build as soon as onboarding, check-in and the live session work. |
| Health Connect permission and policy review rejects the app. | Request only the types used, rationale screen, policy per type, health apps declaration filled before submission. |
| Kotlin learning curve. | Small modules, one new concept per plan step, tests before UI, the iOS code as a readable reference. |
| Scope creep toward parity. | §2 non-goals; anything else waits for an Android V2. |

---

## 14. Left to the builder

- Navigation details, animations, how stats fit (Profile section or fifth tab).
- Dependency injection approach, Compose architecture details, module names.
- The RMSSD validity range, documented.
- Rest-timer scheduling mechanism, within the requirement of §5.4.
- Whether to generate Android strings from the iOS catalogs for shared texts.
- The exact list of reference scenarios beyond the minimum of §6.2.
- The plan's milestones and order, as long as a closed-test build comes early.
