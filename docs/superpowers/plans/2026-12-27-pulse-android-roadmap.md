# Pulse for Android, V1: roadmap

**Spec:** `docs/superpowers/specs/2026-12-26-pulse-android-v1-design.md`

The Android V1 is too large for one plan. It is cut into milestones that each end with working, tested software and
one pull request (or a few). Only A1 has a detailed plan now
(`docs/superpowers/plans/2026-12-27-pulse-android-a1-engine-foundations.md`); each later plan is written when its
milestone starts, from the code as it is then, as was done for the iOS V1.

## A0: Mathéo's manual steps (start now, in parallel with A1)

These take calendar time that code cannot shorten.

- Create a **personal Google Play developer account** (one-time fee) and complete identity verification.
- Check the **Android version of the old phone** (Settings › About phone). Android 9 or later: it can run Pulse.
- Line up **12 testers** with Android phones for the closed test (14 consecutive days), and collect the Google account
  email each one uses on the Play Store.
- Create the **"Pulse Android" website in Umami** (`stats.seonay.eu`) and note its id.

## A1: Foundations and recovery engine (detailed plan)

Gradle project in `android/`, a pure Kotlin engine module, the Android CI job, the reference-case harness generated
by the Swift engine, and the recovery score ported to Kotlin (scorers, HRV baseline, sleep debt, feeling, calculator)
matching Swift exactly.

## A2: Training engine

Port, with reference cases on both sides: session adjustments (`SessionAdjuster`, `VolumeReducer`, `BlockAdjuster`,
`DeloadAdjuster`), load and ACWR (`LoadCalculator`), progression (`ProgressionPolicy`, `LoadProgression`,
`LoadDropRule`, `SetGoal`, `PlateRounding`, `PlateCalculator`, `WarmupPlanner`, `EquivalentLoad`), records
(`OneRepMax`, `RecordBook`, `SessionTonnage`). Out: cycle, fitness age, journal tags, strength trend unless a §5
screen needs it.

## A3: Content and app shell

Content module reading the shared JSON in `Packages/PulseContent/.../Resources/` (exercises, illustrations,
programs; run days hidden). The `:app` module: Compose theme from the design-system tokens, the four tabs, the string
resources pipeline (French source, English), the illustration and muscle-map renderers. CI builds the app and runs
Android Lint.

## A4: Data

Room database for the spec §8 entities, repositories behind interfaces, JSON and CSV export in the iOS format,
delete-all, Auto Backup rules (Health Connect cache and session in progress excluded), migration tests.

## A5: Onboarding, Today, Health Connect → first closed-test build

Onboarding with the "do you wear a watch?" branch, check-in, score card, adjusted session card, Why? screen, rest
day. Optional Health Connect: permissions and rationale screen, incremental reads, night aggregation, the honesty and
diagnostic screen. Ends with the **first closed-test upload**, so testers' phones report what their watches write and
the 14-day clock starts.

## A6: Training

Train tab (programs, routines, library, exercise page, custom exercise, free and past sessions), live session (keypad,
warm-up, plates, replace, kill-and-resume), rest timer with an ongoing notification and a reliable end alert, recap,
Health Connect write. Includes the timer test protocol for testers.

## A7: Planning, stats, profile

Calendar and streak, basic stats, profile and settings, export and delete screens, check-in reminder notification,
anonymous statistics (Umami, opt-out), UI test workflow on an emulator.

## A8: Google Play release

Privacy policy Android section (FR and EN, same URLs), `docs/analytics.md` Android section, listing in FR and EN,
screenshots, Data safety, health apps declaration, accessibility pass (TalkBack, font scale 200 %), Android release
checklist next to `docs/app-store/fiche.md`, production application after the 14-day closed test.
