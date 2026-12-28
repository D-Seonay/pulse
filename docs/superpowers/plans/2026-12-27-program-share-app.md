# Program share link, lot 2 (app): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** From « Mon programme », Pulse shares the active program as a link, and a program link tapped on the iPhone opens a sheet that adds the program in one tap.

**Architecture:** Three layers. `PulseDomain/Sharing` holds the format: the content of a link as value types, the codec (fragment to content and back, with the limits and the shape checks of the site's reader) and the three address forms; it knows nothing of the catalog. `PulseServices/ProgramShare` turns a `Program` into link content, turns link content into a program this version can take (the repairs of §5.4), and saves it. `TrainFeature/Share` holds the share row and the sheet with its model; the app target only carries the link from `.onOpenURL` to the sheet.

**Tech Stack:** Swift 6.4, SwiftUI, Foundation (`NSData.compressed(using: .zlib)`, `JSONSerialization`), Swift Testing. No new dependency, no new target, no data model change.

**Spec:** `docs/superpowers/specs/2026-12-26-program-share-link-design.md` (§5, §6, §7, §10, §11, §12). Lot 1 (the site) is `docs/superpowers/plans/2026-12-27-program-share-site.md`.

## Global Constraints

- Branch `program-share-app`, stacked on `program-share-site`, one pull request, never `master`. No AI attribution in commits.
- English everywhere except text shown to the user: French source in the string catalogs, an English value for every key, French quoted with « ».
- No simulator and no device locally. Local checks: `swift test --package-path Packages/PulseDomain`, `swift test --package-path Packages/PulseFeatures --disable-index-store --filter <suite>`, `make lint`, and the site's `npm` checks. The Mac's disk is nearly full: `df -h /` before every package build, no build under 3.5 GB free, and `make build-app`, `make build-release` and the full `make test-packages` are left to the CI of the pull request.
- SwiftLint `--strict`: lines of 140 characters, files of 400 lines, function bodies of 50 lines, no force unwrap, sorted imports, identifiers of two letters or more.
- Addresses: `https://pulserecovery.app/p#v1.<data>` (app in French), `https://pulserecovery.app/en/p#v1.<data>` (otherwise), `fr.seonay.pulse://program#v1.<data>` (read, never shared).
- Format: `v1.` + base64url without padding of the raw DEFLATE of UTF-8 JSON (§5.2). Limits (§5.3): shared address at most 8,000 characters; fragment at most 8,000 characters when read; inflated JSON at most 100,000 bytes; 1 to 20 days; at most 30 exercises a day, 40 custom exercises, 10 set targets; names cut at 80 code points.
- Reading never throws and never traps: every failure ends in one of three outcomes (a program, a newer version, unreadable).
- `site/src/lib/shared-program/fixtures.json` is the reference of both readers: 69 links, each with its outcome and, for 23 of them, the name, the number of days, the training days in the week and the number of exercises.
- Events (`docs/analytics.md`): `program-shared` (no data), `program-link-opened` (`result`: `ok`, `invalid`, `newer`), `program-imported` (`activated`: bool). None carries anything from a program.
- Nothing of a received program is adapted to the receiver's equipment or pains. A received program never replaces one: it is added, and made active only on « En faire mon programme ».
- No TestFlight upload before pull request #376 is merged and the site is live.

## Review Focus

1. A hostile or damaged link (every prefix of a valid link, numbers of 2^53 − 1, a JSON of unknown keys nested 600 deep, two million zeros deflated): one of the three outcomes, no trap, and nothing out of the editor's bounds reaches a saved program (Tasks 1 and 4).
2. The same link opened twice, or one's own link: a second copy of the program, and no second copy of a custom exercise (Task 5).
3. A sender and a receiver whose custom exercises share a name but not a unit (30 to 60 s against 30 to 60 reps): the sender's exercise is created, never merged (Task 5).
4. A receiver in English with a link made in French: exercise names in English from the receiver's catalog, program and day names as sent, default names in English (Tasks 4 and 7).
5. A receiver with no active program, or a link whose week has no training day: « En faire mon programme » works, the line about the current program and « 0 séance par semaine » are not shown (Task 7).

---

### Task 1: The content of a link and its codec

**Files:**
- Create: `Packages/PulseDomain/Sources/PulseDomain/Sharing/SharedProgram.swift`, `SharedProgramLink.swift`, `SharedProgramParser.swift`, `SharedProgramWriter.swift`
- Test: `Packages/PulseDomain/Tests/PulseDomainTests/SharedProgramFixturesTests.swift`, `SharedProgramLinkTests.swift`, `SharedProgramContentTests.swift`

**Interfaces (produces):**

```swift
public enum SharedProgramLimits {   // fragmentLength 8_000, jsonBytes 100_000, days 20, exercisesPerDay 30,
}                                   // customExercises 40, setTargets 10, nameLength 80
public struct SharedProgram: Sendable, Equatable {
    public var name: String                          // cleaned; empty when the link gives none
    public var week: [Int?]                          // 7 entries, an index into `days` or nil
    public var days: [SharedProgramDay]
    public var customExercises: [SharedCustomExercise?]   // nil: an entry this version cannot represent
    public var sessionsPerWeek: Int { get }          // entries of `week` that are not nil
    public var exerciseCount: Int { get }            // rows of every strength day
}
public struct SharedProgramDay: Sendable, Equatable {
    public enum Content: Sendable, Equatable { case strength([SharedProgramExercise]), run(SharedProgramRun) }
    public var name: String
    public var content: Content
}
public struct SharedProgramExercise: Sendable, Equatable {
    public enum Reference: Sendable, Equatable { case catalog(String), custom(Int) }
    public var reference: Reference
    public var sets: Int, repsMin: Int, repsMax: Int, targetRPE: Double, restSeconds: Int   // as written
    public var supersetGroup: Int?
    public var setTargets: [SetTarget]?              // as written, at most 10
}
public struct SharedProgramRun: Sendable, Equatable {
    public var type: String                          // as written, empty when left out
    public var minutes: Int?, kilometers: Double?
    public var intervals: IntervalWorkout?           // as written, not clamped
}
public struct SharedCustomExercise: Sendable, Equatable {
    public var name: String
    public var primaryMuscle: Muscle, secondaryMuscles: [Muscle], equipment: Equipment
    public var pattern: MovementPattern, region: BodyRegion, loadKind: LoadKind
    public var isUnilateral: Bool, isCompound: Bool, tracksDuration: Bool
    public var incrementKg: Double?, restSeconds: Int?   // nil when left out or not a number
}
public enum SharedProgramReading: Sendable, Equatable { case program(SharedProgram), newer, unreadable }
public enum SharedProgramLink {
    public static func read(fragment: String) -> SharedProgramReading
    public static func fragment(for program: SharedProgram) -> String?   // "v1.<data>"
    public static func cleanName(_ name: String) -> String
}
```

Every public struct has a memberwise `public init`.

**Reading, in this order** (the order of `site/src/lib/shared-program/read.ts` and `program.ts`, which this task mirrors function for function):

1. The fragment is `v`, one or more ASCII digits, a dot, then the data. Otherwise unreadable.
2. The digits read as a number: above 1 is `.newer` (decided before anything else, whatever the length); 0 is unreadable. Leading zeros do not count; a number too long for `Int` is above 1.
3. More than 8,000 UTF-8 bytes in the whole fragment: unreadable.
4. The data holds only `A–Z a–z 0–9 - _`, and its length is not 1 modulo 4: otherwise unreadable. Decoded with Foundation after `-_` become `+/` and padding is added.
5. Inflated with `NSData.decompressed(using: .zlib)` (raw DEFLATE). A failure, or more than 100,000 bytes, is unreadable. The fragment limit bounds what is inflated to about 6 MB (DEFLATE cannot expand more than 1,032 times).
6. Strict UTF-8 (`String(validating:as:)`); one leading U+FEFF is removed, a second one is unreadable.
7. `JSONSerialization.jsonObject(with:)` without options; the root is an object.
8. Values: `object`, `list(longest:)`, `integer` (a number that is not a boolean, whole, of magnitude at most 2^53 − 1), `number` (not a boolean, finite), `text`, `boolean` (a JSON boolean only: `CFBooleanGetTypeID`), `optional` (missing or `null`). A wrong type or a limit exceeded makes the whole link unreadable.
9. Shape, as `parseSharedProgram`: `c` optional list of at most 40; `d` list of at most 20 and at least 1; `w` list of exactly 7; a week entry is an optional integer, and one outside `0..<days.count` reads as nil; a day has `n` (optional text), `x` (optional list of at most 30 rows) and `r` (optional object), both checked, `x` wins, neither is unreadable; a row is a list of at least 6 values (more are ignored): reference (a text, or an integer), sets, repsMin, repsMax (integers), targetRPE (number), restSeconds (integer), then optional supersetGroup (integer) and setTargets (list of at most 10 lists of exactly 2 integers); a run has `y` (optional text), `m` (optional integer), `km` (optional number), `i` (optional object: `wu`, `n`, `es`, `em`, `rec`, `cd` optional integers; intervals are nil unless `n` and exactly one of `es`, `em` are given; `wu`, `rec`, `cd` default to 0).
10. Custom exercise entry: an object; `n` optional text and `td` optional boolean are checked as the site checks them (a wrong type is unreadable). The other keys are read leniently, the site not reading them: the entry is nil (not representable) when its cleaned name is empty, when `pm`, `eq`, `pa` or `rg` is missing or not a raw value of its enum, when `sm` is given and is not a list of `Muscle` raw values, or when `lk` is given and is not a `LoadKind` raw value. `sm` defaults to empty and is kept in `Muscle.allCases` order, without the primary muscle and without repeats; `lk` defaults to `external`; `un` and `co` are true only for a JSON `true`; `inc` is a finite number or nil; `rs` is an integer or nil.
11. Names (`cleanName`), on Unicode scalars: every scalar of category Cc, U+2028, U+2029, U+202A–U+202E and U+2066–U+2069 becomes a space; the ends are trimmed of category Zs and U+FEFF; the name is cut at 80 scalars; its end is trimmed again.

**Writing:** `JSONSerialization` with `.sortedKeys` and `.withoutEscapingSlashes`, then `NSData.compressed(using: .zlib)`, then base64url without padding. `c` is left out when empty; in a custom exercise `sm` (empty), `un`, `co`, `td` (false), `lk` (`external`), `inc` and `rs` (nil) are left out; a nil entry is written `{}`. A row ends at `restSeconds` unless it has a superset group (7 values) or set targets (8 values, the group `null` when it has none). A run writes `y`, then `m`, `km` and `i` only when given; intervals write their five values. A number that is not finite is written 0.

- [ ] **Step 1: Failing tests.**
  - `SharedProgramFixturesTests`: the file is found from `#filePath` (five folders up, then `site/src/lib/shared-program/fixtures.json`) and holds 69 links. For each: `read(fragment:)` gives its `outcome` (`program`, `newer`, `unreadable`); when the fixture has `program`, the content's `name`, `days.count`, `sessionsPerWeek` and `exerciseCount` equal `name`, `days`, `sessionsPerWeek`, `exercises`.
  - `SharedProgramContentTests`: the example of §5.2 (the first fixture) reads as the exact content: week `[0, nil, 1, nil, 0, nil, 2]`; day « Haut » with rows `("bench-press-barbell", 4, 6, 10, 8, 120)` and `(custom 0, 3, 10, 15, 8.5, 60)`; day « Bas » with `push-up` and set targets `[(10, 12), (8, 10), (8, 10)]`; run « Footing » `easy`, 40 minutes; custom « Tirage maison » `lats`, `[biceps]`, `cable`, `verticalPull`, `upper`, 2.5, 90, compound, external, not unilateral, not timed. `fragment(for:)` of that content reads back equal. A content with a superset group alone, intervals in meters and in seconds, a run in kilometers, a nil custom entry and every default reads back equal. The JSON written for a custom exercise at its defaults has exactly the keys `eq`, `n`, `pa`, `pm`, `rg` (inflate the fragment and parse it).
  - `SharedProgramLinkTests`, one test each: `v2.x` and `v10.` followed by 9,000 characters are `.newer`; `v01.` before the data of the example is a program; `v0.`, `V1.`, `v1`, `v.`, an empty text and a 30-digit version are unreadable, unreadable, unreadable, unreadable, unreadable and `.newer`; a JSON of 100,001 bytes is unreadable and one of 100,000 is a program; `3.0` and `3e0` as sets read 3; `true`, `"3"` and `3.5` as sets are unreadable; 2^53 as sets is unreadable and 2^53 − 1 is read; `null` for `c`, a day name, a superset group and set targets reads as left out; unknown keys and a row of 9 values are ignored; a day with a valid `x` and `"r": 5` is unreadable; a byte order mark before the JSON is accepted, two are not; UTF-16 JSON is unreadable; a custom exercise with `"pm": "wings"`, without `eq`, with `"sm": ["biceps", "wings"]` or with `"lk": 3` is a nil entry while the link stays a program, and one with `"td": 1` or `"n": 3` makes the link unreadable; `sm` `["biceps", "lats", "biceps"]` with `pm` `lats` reads `[biceps]`.
  - `cleanName`: `"  Dos\u{00A0}"` gives `Dos`; `"a\nb\tc"` gives `a b c`; a direction override becomes a space; 100 « é » give 80; 79 letters, a space and letters give the 79 letters; `"🏋️\u{200D}♀️"` keeps its zero-width joiner; `"\u{FEFF}Dos\u{FEFF}"` gives `Dos`.
  - Never a trap: every prefix of every fixture fragment shorter than 700 characters, and each of those fragments with one character replaced by `A` at every position, reads as one of the three outcomes; a JSON whose unknown key holds 600 nested lists reads as unreadable or a program; a fragment of `v1.` and 7,997 `A` is unreadable.
- [ ] **Step 2:** `swift test --package-path Packages/PulseDomain --filter SharedProgram`: FAIL (the types do not exist).
- [ ] **Step 3:** Implement. `SharedProgramParser` throws a private error type that `read` turns into `.unreadable`; no `!`, no unchecked subscript, no arithmetic on a value before it is known to be in range.
- [ ] **Step 4:** Same command: PASS. Then `swift test --package-path Packages/PulseDomain`: PASS.
- [ ] **Step 5:** Commit `Read and write the content of a shared program link`.

### Task 2: The three addresses

**Files:**
- Create: `Packages/PulseDomain/Sources/PulseDomain/Sharing/SharedProgramAddress.swift`
- Test: `Packages/PulseDomain/Tests/PulseDomainTests/SharedProgramAddressTests.swift`

**Interfaces (produces):**

```swift
public enum SharedProgramAddress {
    public static let host = "pulserecovery.app"
    public static let appLinkName = "program"
    /// "https://pulserecovery.app/p#<fragment>" in French, "https://pulserecovery.app/en/p#<fragment>" otherwise.
    public static func webAddress(fragment: String, french: Bool) -> String
    /// What follows `#` when `url` is a program link in one of its three forms, as written (no percent-decoding);
    /// empty when it has no fragment; nil when `url` is not a program link.
    public static func fragment(of url: URL) -> String?
}
```

A program link is `https` on the host `pulserecovery.app` (case ignored) with the path `/p` or `/en/p` (one trailing slash accepted), or the scheme `AppLink.scheme` with the host `program`.

- [ ] **Step 1: Failing tests.** `webAddress(fragment: "v1.abc", french: true)` is `https://pulserecovery.app/p#v1.abc`, and `/en/p` with `false`. `fragment(of:)` gives `v1.a-b_c` for the three forms and for `https://PulseRecovery.app/p/#v1.a-b_c`; `""` for `https://pulserecovery.app/p`; `v1.a%2Fb` as written for a percent-encoded fragment; nil for `https://pulserecovery.app/`, `https://pulserecovery.app/p/x#v1.a`, `https://pulserecovery.app/en#v1.a`, `http://pulserecovery.app/p#v1.a`, `https://www.pulserecovery.app/p#v1.a`, `https://example.com/p#v1.a`, `fr.seonay.pulse://today` and `fr.seonay.pulse://program-x#v1.a`. `AppLink(url:)` of `fr.seonay.pulse://program#v1.a` stays nil.
- [ ] **Step 2:** `swift test --package-path Packages/PulseDomain --filter SharedProgramAddress`: FAIL.
- [ ] **Step 3:** Implement with `URLComponents` (`percentEncodedFragment`).
- [ ] **Step 4:** Same command: PASS.
- [ ] **Step 5:** Commit `Recognize the three addresses of a shared program`.

### Task 3: From a program to a link

**Files:**
- Create: `Packages/PulseFeatures/Sources/PulseServices/ProgramShare/ProgramLinkWriter.swift`
- Test: `Packages/PulseFeatures/Tests/PulseServicesTests/ProgramLinkWriterTests.swift`, `Packages/PulseFeatures/Tests/PulseServicesTests/Support/SharedProgramSamples.swift`

**Interfaces:**
- Consumes: `SharedProgram`, `SharedProgramLink.fragment(for:)`, `SharedProgramLink.read(fragment:)`, `SharedProgramAddress.webAddress(fragment:french:)`, `SharedProgramLimits`.
- Produces:

```swift
public enum ProgramShareIssue: Error, Sendable, Equatable { case noDay, tooLarge }
public enum ProgramLinkWriter {
    public static func content(of program: Program, userExercises: [UserExercise]) -> SharedProgram
    public static func address(of program: Program, userExercises: [UserExercise], french: Bool) -> Result<String, ProgramShareIssue>
}
```

`content`: the days by `order`; the week maps each identifier of `weekLayout` to the position of its day (nil for rest, for an unknown identifier and beyond 7 entries; a shorter layout is completed with nil); a strength day writes its exercises by `order`; a `.user` reference becomes the position of its exercise among the custom exercises used, in order of first use (archived ones included); a row whose custom exercise is not in `userExercises` is left out. `address`: `.noDay` without a day; `.tooLarge` when the address is longer than 8,000 characters or when `SharedProgramLink.read` of its own fragment is not a program (so no limit is checked twice).

`SharedProgramSamples` (test support): `static func homeProgram(now:) -> (program: Program, userExercises: [UserExercise])`, a program « Maison » with a superset of two, a held exercise (`plank`), ranges per set, two custom exercises (one counted in time, one archived), guided intervals, a run in kilometers and a day outside the week.

- [ ] **Step 1: Failing tests.** The content of `Program(template:)` for `upper-lower` has 4 days, the week `[0, 1, nil, 2, 3, nil, nil]`, 24 exercises and no custom exercise. For each of the six bundled programs, `address` is a success whose fragment reads back as `content(of:)`. The address of `ppl-6` in French is shorter than 700 characters. `french: false` starts with `https://pulserecovery.app/en/p#v1.`. `homeProgram` gives two custom exercises in order of first use, each row pointing to its position, and reads back equal. A row whose custom exercise is missing is left out and the other rows keep their order. A week identifier that names no day is nil. A program without a day is `.noDay`. A program of 21 days is `.tooLarge`, as is one of 20 days and 40 custom exercises whose 60 names are 80 pseudo-random CJK characters (a fixed linear congruential generator).
- [ ] **Step 2:** `swift test --package-path Packages/PulseFeatures --disable-index-store --filter ProgramLinkWriter`: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Same command: PASS.
- [ ] **Step 5:** Commit `Write the link of a program`.

### Task 4: From a link to a program this version can take

**Files:**
- Create: `Packages/PulseFeatures/Sources/PulseServices/ProgramShare/ReceivedProgram.swift`, `ProgramLinkReader.swift`
- Modify: `Packages/PulseFeatures/Sources/PulseServices/Resources/Localizable.xcstrings` (« Programme reçu » / "Received program", « Séance » / "Workout")
- Test: `Packages/PulseFeatures/Tests/PulseServicesTests/ProgramLinkReaderTests.swift`, `ProgramLinkRepairTests.swift`

**Interfaces:**
- Consumes: Task 1; `RoutineRules`, `RoutineEditor.maxSupersetSize`, `RunDayEditor.normalized(_:)`, `ContentLibrary.exercise(id:)`.
- Produces:

```swift
public struct ReceivedProgram: Sendable, Equatable {
    public var program: Program              // fresh identifiers, no templateID, no block, not archived
    public var customExercises: [UserExercise]   // the sender's, under fresh identifiers `program` refers to
    public var droppedExercises: Int
    public var droppedDays: Int
}
public enum ReceivedProgramReading: Sendable, Equatable { case program(ReceivedProgram), newer, unreadable }
public struct ProgramLinkReader: Sendable {
    public static let incrementBounds = 0.25...20.0      // the bounds of the increment setting
    public static let defaultIncrementKg = 2.5, defaultRestSeconds = 90
    public init(library: ContentLibrary)
    public func read(fragment: String, now: Date) -> ReceivedProgramReading
    public func receive(_ content: SharedProgram, now: Date) -> ReceivedProgram?   // nil: no day left
}
```

**Rules of `receive`, in this order:**

1. A run day whose `type` is not a `RunType` raw value is dropped and counted in `droppedDays`. Otherwise the day is built with the type, the minutes, the kilometers and the intervals as written, then put in shape by `RunDayEditor.normalized` (one goal within `RunDayRules`, blocks within `IntervalWorkout`'s ranges for an intervals run, none otherwise).
2. A strength row is dropped and counted in `droppedExercises` when its catalog identifier is not in the library, or when its index is outside the custom exercises or names a nil entry. A day that loses every row stays, empty.
3. A kept row: sets clamped to `RoutineRules.sets`; the range put in order then both bounds clamped to `RoutineRules.seconds` when the exercise is counted in time (the catalog's `tracksDuration`, or the custom exercise's) and to `RoutineRules.reps` otherwise; RPE rounded to `rpeStep` and clamped to `rpe`; rest through `RoutineRules.routineRest`. Set targets are kept only when there are exactly as many as the clamped sets; each is put in order and clamped, and the row's range then covers them (lowest minimum, highest maximum).
4. Superset groups, on the rows that are left: a run of consecutive rows with the same group is kept when it has 2 to `RoutineEditor.maxSupersetSize` rows, and dissolved otherwise; the groups kept are numbered from 1. `order` runs from 0.
5. A day name that is empty becomes « Séance »; a program name that is empty becomes « Programme reçu » (strings of `PulseServices`).
6. No day left: nil. Otherwise each week entry follows its day to its new position, or becomes nil when the day was dropped; `sessionsPerWeek` is the number of entries left.
7. `customExercises` holds only the entries a kept row uses, in their order, each as a `UserExercise` with a fresh identifier: increment `inc ?? 2.5` clamped to `incrementBounds`, rest `RoutineRules.routineRest(rs ?? 90)`, not archived, created and updated at `now`.

- [ ] **Step 1: Failing tests.**
  - `ProgramLinkReaderTests`: for each bundled template, `ProgramLinkWriter.address` then `read(fragment:)` gives a program equal to `Program(template:now:)` once identifiers, dates and `templateID` are set aside (a `shape` helper compares names, kinds, run fields, week positions and exercises without their identifiers), with nothing dropped. `homeProgram` comes back with the same shape and its two custom exercises field for field. The five fixtures without facts, by name: « A row that points outside the custom exercises… » drops 1 exercise and keeps 1; « A custom exercise without a name… » drops 1 and creates none; « A catalog identifier this version does not know… » drops 1; « A run type this version does not know… » drops 1 day and keeps the strength day; « Numbers outside the bounds of the editor » has every number inside `RoutineRules` (`RoutineRules.issues` is empty for each exercise). A link with only an unknown run type is `.unreadable`; `v2.x` is `.newer`. Default names: « Programme reçu » and « Séance », and "Received program" and "Workout" inside `AppLanguage.inEnglish`.
  - `ProgramLinkRepairTests`, on contents built by hand: sets 0 and 99 become 1 and 10; reps `(40, 3)` become `3…30`, and `(2, 9_000)` on `plank` become `5…5_400`; RPE 3, 7.3 and 12 become 6, 7.5 and 10; rest 7, 100 and 900 become 0, 105 and 300; integers of ±(2^53 − 1) everywhere give no trap; three targets for three sets are kept, ordered and clamped, and the row's range covers them; two targets for three sets are removed; groups `[1, 1, nil, 2]` become `[1, 1, nil, nil]`; six rows of one group lose it; `[1, 1]` whose second row is unknown leaves one row without a group; `[7, 7, 3, 3]` becomes `[1, 1, 2, 2]`; a week `[0, 1, 2, nil, 1, nil, nil]` whose day 1 is dropped becomes days at positions `[0, nil, 1, nil, nil, nil, nil]` and 2 sessions; a run of `intervals` with blocks out of range is clamped and has no goal; a run of `easy` with blocks loses them; both `m` and `km` keep the minutes; `km` 0.2 becomes 1; a custom exercise no row uses is not carried; `inc` 0 becomes 0.25, `inc` nil 2.5, `rs` nil 90, `rs` 1_000 becomes 300; a retired catalog exercise is kept.
- [ ] **Step 2:** `swift test --package-path Packages/PulseFeatures --disable-index-store --filter ProgramLink`: FAIL.
- [ ] **Step 3:** Implement. Clamp before any arithmetic.
- [ ] **Step 4:** Same command: PASS.
- [ ] **Step 5:** Commit `Turn a shared link into a program within the editor's bounds`.

### Task 5: Saving a received program, and the three events

**Files:**
- Create: `Packages/PulseFeatures/Sources/PulseServices/ProgramShare/ProgramImporter.swift`
- Modify: `Packages/PulseFeatures/Sources/PulseServices/Analytics/AnalyticsEvent+Catalog.swift`, `docs/analytics.md`, `Packages/PulseFeatures/Tests/PulseServicesTests/UmamiAnalyticsTests.swift` (the three events join `eventNamesAreKebabCase`)
- Test: `Packages/PulseFeatures/Tests/PulseServicesTests/ProgramImporterTests.swift`

**Interfaces:**
- Consumes: `ReceivedProgram` (Task 4).
- Produces:

```swift
public extension AnalyticsEvent {
    static let programShared = AnalyticsEvent(name: "program-shared")
    enum ProgramLinkResult: String, Sendable { case ok, invalid, newer }
    static func programLinkOpened(_ result: ProgramLinkResult) -> AnalyticsEvent   // data ["result": .string(...)]
    static func programImported(activated: Bool) -> AnalyticsEvent                 // data ["activated": .bool(...)]
}
public enum ProgramImportError: Error, Sendable, Equatable { case noProfile }
public struct ProgramImporter: Sendable {
    public init(programs: any ProgramRepository, userExercises: any UserExerciseRepository, profiles: any ProfileRepository,
                now: @escaping @Sendable () -> Date, analytics: any AnalyticsTracking = NoAnalytics())
    /// The sender's exercises that saving `received` would add to the user's.
    public func newExercises(for received: ReceivedProgram) async throws -> [UserExercise]
    @discardableResult public func save(_ received: ReceivedProgram, activate: Bool) async throws -> Program
}
```

`save`: with `activate`, a missing profile throws `noProfile` before anything is written. Each received custom exercise, in order, is matched with the first of the user's exercises that are not archived, then of those this import already keeps, whose name is the same once case and accents are folded (`folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)`) and whose `tracksDuration` is the same; a matched one is reused and the program's references are rewritten to it, the others are saved. Then the program is saved, then `activeProgramID` is set through `profiles.update` (as `ProgramEditorModel.makeActive`), then `program-imported` is tracked. `docs/analytics.md` gets the three rows of §10 in its Events table.

- [ ] **Step 1: Failing tests.** Saving `homeProgram`'s link creates one program and two exercises, and every `.user` reference of the saved program names a saved exercise. A second save of the same link creates a second program with other identifiers and no exercise. « TIRAGE MAISON » matches « Tirage maison », and « Developpe » matches « Développé ». A same-named exercise counted the other way is not reused and a second one is created. An archived match is not reused. Two entries of one link with the same name and unit become one exercise. `activate: true` sets `activeProgramID`, leaves the previous program unarchived and its `updatedAt` untouched; `activate: false` leaves `activeProgramID` as it was. Without a profile, `activate: true` throws `noProfile` and saves no program and no exercise. A programs repository that fails makes `save` throw and tracks nothing. `program-imported` is tracked once with `activated` true, then false. `newExercises` gives 2 before the first save and 0 after it. The saved program has no `templateID`, no block and is not archived. `programLinkOpened(.newer)` has the name `program-link-opened` and the data `["result": .string("newer")]`.
- [ ] **Step 2:** `swift test --package-path Packages/PulseFeatures --disable-index-store --filter "ProgramImporter|AnalyticsBucket"`: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Same command: PASS.
- [ ] **Step 5:** Commit `Save a received program and reuse the custom exercises it names`.

### Task 6: The share row of « Mon programme »

**Files:**
- Create: `Packages/PulseFeatures/Sources/TrainFeature/Editor/ProgramShareRow.swift`
- Modify: `TrainFeature/TrainEnvironment.swift` (`analytics`, last parameter, `NoAnalytics()` by default), `Editor/ProgramEditorModel.swift`, `Editor/ProgramEditorView.swift`, `TrainText+Routines.swift`, `Resources/Localizable.xcstrings`, `Pulse/AppDependencies+Environments.swift` (`analytics: analytics.tracker`)
- Test: `Packages/PulseFeatures/Tests/TrainFeatureTests/ProgramEditorShareTests.swift`

**Interfaces:**
- Consumes: `ProgramLinkWriter.address`, `ProgramShareIssue`, `AnalyticsEvent.programShared`.
- Produces: `TrainEnvironment.analytics: any AnalyticsTracking`; `ProgramEditorModel.shareLink: Result<URL, ProgramShareIssue>?` (nil without an active program; recomputed after every load and every change of the program, in the app's language through `PulseLocale.isFrench()`); `ProgramEditorModel.shareTapped()`; `TrainText.shareMessage(programName:) -> String`; `TrainText.shareNote(_ link: Result<URL, ProgramShareIssue>) -> String`; `struct ProgramShareRow: View { let name: String; let link: Result<URL, ProgramShareIssue>; let onShare: () -> Void }`.

Strings (French key, English value):
- « Partager le programme » / "Share program"
- « Mon programme « %@ » sur Pulse » / "My program “%@” on Pulse"
- « Le lien contient ton programme : jours, exercices, séries et repos. Toute personne qui a le lien peut le lire. » / "The link contains your program: days, exercises, sets and rest. Anyone who has the link can read it."
- « Ajoute une routine ou une course pour partager ce programme. » / "Add a routine or a run to share this program."
- « Ce programme est trop grand pour tenir dans un lien. Retire des routines ou des exercices pour le partager. » / "This program is too large to fit in a link. Remove routines or exercises to share it."

The row sits in the « Programme actif » section, under the rename row; `shareNote` is the footer of that section. With a link it is a `ShareLink(item: url, subject: Text(name), message: Text(shareMessage))`, and `shareTapped` runs on its tap (`simultaneousGesture`); without one it is the same label, disabled.

- [ ] **Step 1: Failing tests.** After `adopt("upper-lower")`, `shareLink` is a success whose `SharedProgramAddress.fragment(of:)` reads as a program named like the model's, and its address starts with `https://pulserecovery.app/p#`. After `rename("Été")` the link reads « Été ». Inside `AppLanguage.inEnglish`, a reload gives `/en/p#`. A program made with `createEmpty` is `.failure(.noDay)`, and a success after `addRoutine`. A model without a program has a nil `shareLink`. A custom exercise added to a routine and saved travels in the link after `load()`. `shareTapped()` twice records `["program-shared", "program-shared"]` on a `RecordingAnalytics` and no data. `shareMessage(programName: "Haut / Bas")` is « Mon programme « Haut / Bas » sur Pulse », and "My program “Haut / Bas” on Pulse" in English. `shareNote` gives the three notes for a success, `.noDay` and `.tooLarge`.
- [ ] **Step 2:** `swift test --package-path Packages/PulseFeatures --disable-index-store --filter ProgramEditorShare`: FAIL.
- [ ] **Step 3:** Implement; add the five keys to the catalog (both languages, `translated`).
- [ ] **Step 4:** Same command: PASS. `scripts/check-localizations.py`: every key has its English value.
- [ ] **Step 5:** Commit `Share the active program as a link from « Mon programme »`.

### Task 7: The sheet of a received program

**Files:**
- Create: `Packages/PulseFeatures/Sources/TrainFeature/Share/ReceivedProgramModel.swift`, `ReceivedProgramSummary.swift`, `ReceivedProgramSheet.swift`, `ReceivedProgramSections.swift`
- Modify: `TrainFeature/TrainModel.swift`, `TrainFeature/Views/TrainView.swift`, `TrainFeature/TrainText+Routines.swift`, `Resources/Localizable.xcstrings`
- Test: `Packages/PulseFeatures/Tests/TrainFeatureTests/ReceivedProgramModelTests.swift`, `ReceivedProgramSummaryTests.swift`

**Interfaces:**
- Consumes: `ProgramLinkReader`, `ProgramImporter`, `ReceivedProgram`, the three events, `TrainEnvironment.analytics`.
- Produces:

```swift
public struct ReceivedProgramSummary: Sendable, Equatable {
    public struct Row: Sendable, Equatable { public var title: String; public var detail: String }
    public struct Day: Sendable, Equatable, Identifiable {
        public var id: UUID; public var name: String; public var rows: [Row]; public var isRun: Bool
    }
    public var name: String
    public var sessionsLine: String?     // « 4 séances par semaine »; nil without a training day
    public var week: [Row]               // 7 rows: « Lundi » and the day's name, or « Repos »
    public var days: [Day]
    public var notices: [String]
    public var mentionsCurrentProgram: Bool   // the user has an active program
}
@MainActor @Observable public final class ReceivedProgramModel {
    public enum Content: Equatable { case loading, program(ReceivedProgramSummary), newer, unreadable }
    public enum Completion: Equatable { case activated, added }
    public private(set) var content: Content       // .loading at first
    public private(set) var completion: Completion?
    public private(set) var errorMessage: String?
    public private(set) var isSaving: Bool
    init(environment: TrainEnvironment, fragment: String, onSaved: @escaping @MainActor () -> Void = {})
    public func load() async          // reads the link once and tracks `program-link-opened` once
    public func makeActive() async    // saves and activates: completion = .activated
    public func addOnly() async       // saves only: completion = .added
}
public struct ReceivedProgramSheet: View {
    public init(model: ReceivedProgramModel, onClose: @escaping () -> Void, onActivated: @escaping () -> Void)
}
// TrainModel
public private(set) var programsVersion: Int                    // changes when a received program is saved
public func receivedProgramModel(id: UUID, fragment: String) -> ReceivedProgramModel   // the same model for the same id
// TrainText
static func routineExerciseVolume(_ exercise: RoutineExercise, tracksDuration: Bool) -> String   // « 4 × 6–10 »
```

Behaviour: a row of a strength day is the exercise's name from the receiver's directory (the received custom exercises included) and `routineExerciseVolume` (the first part of today's `routineExerciseSummary`, which now calls it); a run day has one row, its name and `TrainText.runSummary`. A successful save calls `environment.onDataChanged()` and `onSaved` (which raises `programsVersion`; `TrainView` gives the pushed program editor `.id(model.programsVersion)` so it reads the programs again). A failed save sets `errorMessage` and leaves `completion` nil. A second call while saving, or after a completion, does nothing. The sheet shows the title « Programme reçu » and « Fermer »; for a program: the name, `sessionsLine`, a « Semaine » section, one section per day, the notices, then « En faire mon programme » (with the line about the current program when `mentionsCurrentProgram`) and « Ajouter sans l'activer »; after `.added`, the confirmation and « Fermer » in place of the two buttons; after `.activated` it calls `onActivated`. `.newer` and `.unreadable` show their sentence and « Fermer » only.

Strings (French key, English value):
- « Programme reçu » / "Received program"
- « En faire mon programme » / "Make it my program"
- « Ton programme actuel reste dans tes programmes. » / "Your current program stays in your programs."
- « Ajouter sans l'activer » / "Add without activating"
- « Programme ajouté. Tu le retrouves dans Séance › Mon programme. » / "Program added. You'll find it in Train › My program."
- « Pulse n'a pas pu ajouter ce programme. » / "Pulse couldn't add this program."
- « Ce lien a été créé avec une version plus récente de Pulse. Mets l'app à jour pour l'ouvrir. » / "This link was made with a newer version of Pulse. Update the app to open it."
- « Ce lien de programme est incomplet ou abîmé. Demande à la personne de te le renvoyer. » / "This program link is incomplete or damaged. Ask the person to send it again."
- « 1 exercice créé par l'expéditeur sera ajouté à tes exercices. » / "1 exercise created by the sender will be added to your exercises."
- « %lld exercices créés par l'expéditeur seront ajoutés à tes exercices. » / "%lld exercises created by the sender will be added to your exercises."
- « 1 exercice inconnu de cette version n'est pas repris. Mets Pulse à jour pour l'avoir. » / "1 exercise this version does not know is left out. Update Pulse to get it."
- « %lld exercices inconnus de cette version ne sont pas repris. Mets Pulse à jour pour les avoir. » / "%lld exercises this version does not know are left out. Update Pulse to get them."
- « 1 course d'un type inconnu de cette version n'est pas reprise. Mets Pulse à jour pour l'avoir. » / "1 run of a type this version does not know is left out. Update Pulse to get it."
- « %lld courses d'un type inconnu de cette version ne sont pas reprises. Mets Pulse à jour pour les avoir. » / "%lld runs of a type this version does not know are left out. Update Pulse to get them."

- [ ] **Step 1: Failing tests.**
  - `ReceivedProgramModelTests` (on `TrainFixture`, with a `RecordingAnalytics`): the example of §5.2 loads as a program named « Haut / Bas » with « 4 séances par semaine », the week « Lundi » « Haut », « Mardi » « Repos », « Mercredi » « Bas »…, the rows « Développé couché » … with `4 × 6–10`, « Tirage maison » with `3 × 10–15`, the run row « Sortie facile · 40 min », and the notice about 1 created exercise; one `program-link-opened` with `ok`, and still one after a second `load()`. `v2.x` is `.newer` with `newer`; an empty fragment is `.unreadable` with `invalid`. `makeActive()` saves the program, sets `activeProgramID`, gives `.activated`, calls `onDataChanged` and `onSaved` once and tracks `program-imported` with `activated` true; a second `makeActive()` saves nothing more. `addOnly()` leaves the active program, gives `.added` and tracks `activated` false. With a programs repository that fails, `makeActive()` sets the error message, leaves `completion` nil, and a later call can succeed. With an active program `mentionsCurrentProgram` is true, without one it is false. A user who already has « Tirage maison » counted the same way gets no notice about created exercises. `TrainModel.receivedProgramModel` returns the same object for the same `id` and another one for another `id`, and `programsVersion` rises after a save.
  - `ReceivedProgramSummaryTests`: in English (`AppLanguage.inEnglish`) the example gives "Bench press…" from the catalog, the day names « Haut » and « Bas » as sent, "4 workouts per week", "Monday" and "Rest", and "1 exercise created by the sender will be added to your exercises."; a week with no training day gives a nil `sessionsLine`; 2 created, 1 and 3 dropped exercises and 1 and 2 dropped runs give their sentences in both numbers; a link with no name and an unnamed day shows « Programme reçu » and « Séance »; `routineExerciseVolume` gives `4 × 6–10`, « Par série · 4–12 » and `3 × 30–60 s`, and `routineExerciseSummary` is unchanged for the three.
- [ ] **Step 2:** `swift test --package-path Packages/PulseFeatures --disable-index-store --filter ReceivedProgram`: FAIL.
- [ ] **Step 3:** Implement; add the keys to the catalog.
- [ ] **Step 4:** Same command: PASS. `scripts/check-localizations.py` passes.
- [ ] **Step 5:** Commit `Show a received program and add it in one tap`.

### Task 8: The link reaches the sheet

**Files:**
- Create: `Pulse/Root/MainTabView+SharedProgram.swift`
- Modify: `Pulse/Root/AppRouter.swift`, `Pulse/Root/AppRootView.swift`, `Pulse/Root/MainTabView.swift` (one line), `Pulse/Pulse.entitlements`
- Test: `PulseTests/AppRouterTests.swift` (app-hosted: compiled by `make build-app` in CI, run by the « Tests de l'app » workflow)

**Interfaces:**
- Consumes: `SharedProgramAddress.fragment(of:)`, `TrainModel.receivedProgramModel(id:fragment:)`, `ReceivedProgramSheet`.
- Produces: `struct SharedProgramRequest: Identifiable, Equatable { let id = UUID(); let fragment: String }`; `AppRouter.sharedProgram: SharedProgramRequest?`; `AppRouter.open(_ url: URL)` (a program link sets `sharedProgram`, anything else goes through `AppLink(url:)` as today); `MainTabView.shownSharedProgram: Binding<SharedProgramRequest?>` (nil while `liveSession.isPresented`, `run.isPresented`, `pastSession.isPresented` or `router.weekReview != nil`; its setter writes the router); `MainTabView.sharedProgramSheet(_:)`.

`dropPendingRequests` leaves `sharedProgram` alone. `AppRootView` calls `router.open(url)` from `.onOpenURL`. The sheet closes with `router.sharedProgram = nil`; on `onActivated` it also selects the « Séance » tab. `Pulse.entitlements` gains `com.apple.developer.associated-domains` with the single value `applinks:pulserecovery.app`.

- [ ] **Step 1: Tests** in `AppRouterTests`: each of the three addresses sets `sharedProgram` with its fragment and leaves the selected tab; a second link replaces the first with another `id`; `dropPendingRequests()` keeps it while it clears `weekReview`; `https://pulserecovery.app/p` (no fragment) sets a request with an empty fragment; `fr.seonay.pulse://planning` still selects the Planning tab and sets no request; `https://pulserecovery.app/guides` does nothing.
- [ ] **Step 2:** Implement.
- [ ] **Step 3:** `make lint`: PASS (SwiftLint, Info.plist keys, privacy manifests, string catalogs). The build of the app and of these tests is the CI's (`make build-app`, `make build-release`).
- [ ] **Step 4:** Commit `Open a program link on the sheet of the received program`.

### Task 9: Links made by the app, read by the site; the documents

**Files:**
- Create: `Packages/PulseFeatures/Tests/PulseServicesTests/AppMadeLinksTests.swift`, `site/src/lib/shared-program/app-links.json` (written by that test), `site/src/lib/shared-program/app-links.test.ts`
- Modify: `.github/workflows/ci.yml` (the two JSON files of `site/src/lib/shared-program/` that the packages read also set `app=true`), `docs/app-store/fiche.md`, `docs/superpowers/specs/2026-12-26-program-share-link-design.md`, `site/README.md`, `AGENTS.md` (Known traps)

**Interfaces:**
- Consumes: `ProgramLinkWriter`, `SharedProgramSamples.homeProgram`, the site's `readShareLink`.
- Produces: `app-links.json`, a list of `{ "name", "fragment", "outcome": "program", "program": { "name", "days", "sessionsPerWeek", "exercises" } }` (the shape of `fixtures.json`): the six bundled programs in French and `homeProgram`.

`AppMadeLinksTests`: with `PULSE_WRITE_APP_LINKS=1` it writes the file (found from `#filePath`); without it, for each sample it finds the entry of the same name and checks that the entry's fragment reads (`SharedProgramLink.read`) as the content `ProgramLinkWriter` gives today, and that the entry's facts are those of the program. Two encoders may write different characters: no test compares fragments.

Documents: `fiche.md` gets, at its end, a section « 7. Next submission: sharing a program by link » with the « Nouveautés » line in French and in English and what does not change (App Privacy, permissions); the design document gets, in §13, the points settled while building the app (what the app's reader does with the hand-written links of §5.4, the reason shown when a program has no day, the week review making the sheet wait); `site/README.md` names `app-links.json`; `AGENTS.md` says, in « Known traps », that the two JSON files are read by both sides and how to write `app-links.json` again.

- [ ] **Step 1: Failing tests.** `AppMadeLinksTests` (the file does not exist) and `app-links.test.ts`: the file holds at least 7 links, each reads with `readShareLink` as a program whose name, days, training days in the week and exercises are the entry's.
- [ ] **Step 2:** `swift test --package-path Packages/PulseFeatures --disable-index-store --filter AppMadeLinks` and `cd site && npx vitest run src/lib/shared-program/app-links.test.ts`: FAIL.
- [ ] **Step 3:** `PULSE_WRITE_APP_LINKS=1 swift test --package-path Packages/PulseFeatures --disable-index-store --filter AppMadeLinks` writes the file; update the workflow and the documents.
- [ ] **Step 4:** Both commands: PASS. Then `cd site && npm run lint && npm run typecheck && npm test && npm run build`, `make lint`, `swift test --package-path Packages/PulseDomain`, and `swift test --package-path Packages/PulseFeatures --disable-index-store` when the disk allows it.
- [ ] **Step 5:** Commit `Have the site read links made by the app`.
