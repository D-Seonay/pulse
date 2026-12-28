# Working on Pulse

Rules for coding agents (Claude Code, Codex, Gemini, Copilot and others) and for anyone new to the repository. `CLAUDE.md` imports this file, so there is a single set of rules.

Pulse is a native iOS app (Swift 6, SwiftUI, SwiftData with CloudKit, HealthKit) that adapts the day's workout to the user's recovery. It is live on the App Store. The repository also holds the marketing site and the public pages the app links to.

## Layout

| Path | What it holds |
| :--- | :--- |
| `Pulse/` | App target: entry point, dependency injection (`AppDependencies`), navigation |
| `PulseWidgets/` | Widgets and the Live Activity views |
| `Packages/PulseDomain` | Pure entities and value types, no UI and no storage |
| `Packages/PulseRecoveryEngine` | Recovery score and training-load algorithms, tested on JSON fixtures |
| `Packages/PulseHealth` | HealthKit behind the `HealthReading` protocol (iOS only) |
| `Packages/PulsePersistence` | SwiftData models, schema versions, CloudKit sync, export |
| `Packages/PulseContent` | Bundled exercises and programs (JSON, French and English) |
| `Packages/PulseDesignSystem` | Tokens, components, muscle map, share cards |
| `Packages/PulseFeatures` | Screens and services, one target per feature |
| `Packages/PulseLiveActivity` | Live Activity attributes and intents shared by the app and the widgets |
| `PulseTests/`, `PulseUITests/` | App-hosted tests and UI tests (they need a simulator) |
| `site/` | Marketing site (Next.js), deployed by Vercel from `master` |
| `docs/` | GitHub Pages (privacy and support pages), App Store listing, CI notes, specs and plans |

## Hard rules

1. **No simulator and no device on the maintainer's Mac.** Never run `xcodebuild test`, `test-without-building`, `make test`, `make test-app`, `simctl` or any device automation locally. The maintainer tests by hand on his iPhone. Simulator tests belong to CI (see "Verifying a change").
2. **Never merge without an explicit go.** A pull request is merged only when the maintainer says so in the current conversation. A plan that mentions an integration branch is not a go. Stop at "green and mergeable".
3. **Never commit or push to `master`.** One branch and one pull request per lot. The main checkout is shared with the maintainer, who may commit or switch branches at any time: run `git branch --show-current` before every commit and push with an explicit refspec (`git push origin <branch>`). Use a separate worktree for a large lot, and never leave a merge or a rebase half done in the shared checkout.
4. **English only.** Identifiers, file names, comments, test names, commit messages, pull request titles and bodies, documentation, CLI options and JSON keys are written in English. The only French in the repository is text shown to the end user: the string catalogs use French as their source language. Test and log messages, `#Preview` names and script output follow the same rule; a message that quotes the interface keeps the French words between « ». Never "translate" a user-facing string, a persisted raw value or a content identifier while cleaning up.
5. **Stay in scope.** Do not bring back something the maintainer ruled out, and say so when an issue contradicts an earlier decision. A large new feature (a new target, a new platform, a schema change) needs his yes on that feature, not a generic "continue".
6. **No AI attribution in commits.** No `Co-Authored-By` trailer and no mention of an AI co-author.

## Before you commit

- `git status --short`, then add new files by name: `git add -u` skips untracked files, and a commit that misses a new source file does not build.
- Run lint and tests as their own step and read the result. Never chain a commit after a command that can fail (`lint; commit`).
- Leave local tool folders and working files out of the commit (`.agents/`, `.gemini/`, `marketing/` are ignored on purpose).

## Verifying a change

Everything below runs without a simulator.

| Command | What it checks |
| :--- | :--- |
| `make lint` | SwiftLint `--strict` (the version in `.swiftlint-version`), Info.plist keys, privacy manifests, string catalogs |
| `make test-packages` | `swift test` for every package, on macOS |
| `swift test --package-path Packages/<Name>` | One package |
| `make build-app` | Debug build of the app and of every test target, nothing executed |
| `make build-release` | Release build of the packages and the app, plus the version check |
| `cd site && npm run lint && npm run typecheck && npm test && npm run build` | The site |

- GitHub Actions (`.github/workflows/ci.yml`) runs all of these on every pull request. Its job names are required status checks on `master`: renaming a job means updating the branch protection in the same pass.
- The app-hosted tests and the UI tests only run on a simulator, in the `Tests de l'app` workflow (`.github/workflows/tests-app.yml`). They are not a substitute for a check on a real iPhone.
- SwiftLint is strict, so warnings fail: lines over 140 characters, files over 400 lines, function bodies over 50 lines.
- Include `make build-release` in the final check: code under `#if DEBUG` can hide a Release-only break.

## Pull requests

- Say what changed and why, then two lists when they apply:
  - **Manual steps for the maintainer**: anything only he can do (CloudKit schema deployment, App Store Connect, a setting on his iPhone).
  - **To check on iPhone**: what could not be verified without a device.
- When a lot that changes the app is finished and verified: push, open the pull request and upload a TestFlight build so he can test it. Do not offer a menu of options. A lot that changes no app code (documentation, CI, site) needs no build.
- `master` is protected: a commit lands only once the five CI checks are green on it, and the rule applies to administrators too. When the maintainer says to merge while the checks are still running, queue the merge with `gh pr merge <number> --auto --merge`. Never lift the protection to go faster.

## Data model and CloudKit

- Synced models are listed in `PersistenceStack.syncedModels`; local-only models (Apple Health caches, the session in progress, drafts) in `localModels`. Values read from Apple Health never go to iCloud.
- A change to a model needs a new `PulseSchemaV<n>` and a migration stage in `PulseMigrationPlan`. Synced models must follow the CloudKit rules (optional or defaulted properties, optional relationships with an inverse, no unique constraint).
- The CloudKit production schema is deployed by hand by the maintainer, from a Debug build on his iPhone and the CloudKit Console. The steps are in the release checklist at the end of `docs/app-store/fiche.md`. Production is additive only: a deployed record type or field can never be removed.
- A pull request that changes a synced model lists the new record types and fields (`CD_<Model>`, `CD_<property>`) under "Manual steps for the maintainer".
- Before submitting a build to App Review, check that the production schema matches the schema version of that build. If it does not, say so first and let him decide: without it iCloud sync does not work for App Store users.

## Strings and locales

- User-facing text lives in `Localizable.xcstrings`, one catalog per feature, French source with an English translation for every key. `scripts/check-localizations.py` (part of `make lint`) fails on a missing translation or a mismatched format specifier.
- Package tests run in French (France, Europe/Paris) and compare French strings. Use `AppLanguage.inEnglish { }` from `PulseLocaleTesting` to assert the English output.
- The string catalogs are the most conflict-prone files of the repository: rebase early when two lots touch the same feature.

## Releases

- `CFBundleShortVersionString` must be the same in `Pulse/Info.plist` and `PulseWidgets/Info.plist` (`make check-versions`). App Store Connect assigns the build number.
- Once Apple approves a version, its TestFlight train is closed: raise the version in both files before the next upload.
- TestFlight builds are archived and uploaded from the maintainer's Mac with the Xcode account signed in there (`xcodebuild archive`, then `xcodebuild -exportArchive` with an `app-store-connect` export options plist set to upload). Xcode Cloud only runs SwiftLint (`ci_scripts/ci_post_clone.sh`).
- The App Store listing, the review notes and the release checklist are in `docs/app-store/fiche.md`. Keep the listing true to what the build does.

## Things that must not move

- `docs/confidentialite/` and `docs/support/`: the app links to these URLs.
- Exercise and program identifiers in `Packages/PulseContent`, and every raw value stored by SwiftData.
- Analytics event names documented in `docs/analytics.md`.

## Known traps

- `xcodebuild` needs to run outside a sandboxed shell. With Xcode 27, `-quiet` prints nothing on success: trust the exit code.
- `StatsServiceTests.aYearOfSessionsIsFast` is a timing guard. It fails when the machine is under load: run it again on an idle machine before investigating.
- Adding an exercise means raising `ContentValidator.expectedExerciseCount`, `contentVersion`, the counts hard-coded in the content and directory tests, the README and `site/src/components/sections/numbers-data.ts`, then regenerating the exercise names of the site (`cd site && npm run exercise-names`). Renaming an exercise needs the regeneration too: the page of a shared program names the exercises with that file.
- In Swift Charts, category names on the Y axis overlap the marks: draw the row names outside the chart.
- Two files of `site/src/lib/shared-program/` are read by the tests of the site and by those of the packages, and a change to either runs both in CI: `fixtures.json` (the links the page and the app must read the same way) and `app-links.json` (links written by the app's encoder). `app-links.json` is never edited by hand: when `AppMadeLinksTests` fails after a change to what the app writes in a link or to a bundled program, write it again with `PULSE_WRITE_APP_LINKS=1 swift test --package-path Packages/PulseFeatures --filter AppMadeLinks`, then run the site's tests.
- Specs and plans are in `docs/superpowers/`. They record decisions at the time they were written; the code is the reference.
