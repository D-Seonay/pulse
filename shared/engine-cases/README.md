# Engine reference cases

Pulse has two implementations of the recovery engine: Swift (`Packages/PulseRecoveryEngine`, the iOS app) and Kotlin
(`android/core/engine`, the Android app). The JSON files in this folder keep them identical.

- **Swift is the source of truth.** The tests in `Packages/PulseRecoveryEngine/Tests/PulseRecoveryEngineTests/EngineCases/`
  compute every case with the real Swift engine and fail when a committed file is not exactly what they compute.
- **Kotlin must reproduce them.** The tests in `android/core/engine/src/test/kotlin/fr/seonay/pulse/engine/cases/` read
  the same files: integers and categories must be equal, decimals within 1e-9.

| File | What it pins |
| :--- | :--- |
| `scorers.json` | HRV, resting heart rate, sleep and check-in scorers, score rounding, the check-in feeling |
| `hrv-baseline.json` | HRV baseline: median, spread (MAD), floor, invalid values, z-scores |
| `sleep-debt.json` | Sleep debt over 7 nights and the sleep factor |
| `recovery/*.json` | Whole days through the recovery calculator: one input (night, history, sleep goal, check-in) and its result |

## Changing an engine or adding a case

A change to either engine lands with the cases updated, and both test suites green.

- **Scalar files** (`scorers.json`, `hrv-baseline.json`, `sleep-debt.json`): the inputs are written in the Swift tests.
- **Recovery cases**: write a new `recovery/<name>.json` with only `name` and `input` (no `expected`).

Then regenerate the files:

- **On a Mac:** `PULSE_WRITE_ENGINE_CASES=1 swift test --package-path Packages/PulseRecoveryEngine` rewrites the files in
  place.
- **Without Swift (Windows):** push the branch. The `Lint et tests des packages` job fails and uploads the expected files
  as the `engine-cases` artifact. Download it to an empty folder (`gh` does not overwrite files), copy it over this one,
  read the diff, commit and push:

  ```sh
  gh run download <run-id> -n engine-cases -D <empty folder>
  cp -r <empty folder>/. shared/engine-cases/
  ```

Never edit an `expected` block by hand: it would only move the disagreement into the Swift tests.
