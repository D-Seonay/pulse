# Pulse for Android

The Android version of Pulse, in progress. What it is and why: `docs/superpowers/specs/2026-12-26-pulse-android-v1-design.md`.
Milestones: `docs/superpowers/plans/2026-12-27-pulse-android-roadmap.md`.

## Modules

| Module | What it holds |
| :--- | :--- |
| `core/engine` | Pure Kotlin (no Android SDK): the domain types and the recovery engine ported from `Packages/PulseRecoveryEngine` |

## Running the checks

Gradle needs a JDK 17 or later in `JAVA_HOME`. Android Studio ships one (`<Android Studio>/jbr`).

```sh
cd android
./gradlew check
```

`check` runs the unit tests and ktlint. The engine tests read the reference cases in `../shared/engine-cases/`, which the
Swift engine generates: the Kotlin engine must reproduce them exactly. See `shared/engine-cases/README.md`.
