# Program share link, lot 1 (site): implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The site shows a program carried by the fragment of a link (`/p#v1.<data>`, `/en/p#v1.<data>`), serves the associated domain file, and never lets the fragment reach the audience server.

**Architecture:** A pure reader in `site/src/lib/shared-program/` turns a fragment into one of four outcomes (a program, a newer version, unreadable, a browser that cannot inflate), and a pure text module prints it. A client component reads `location.hash` and renders. The two pages live in route groups of their own, whose root layouts load the audience script without error reports. The associated domain file is a route handler.

**Tech Stack:** Next.js 16.4 (App Router, Cache Components), React 19, TypeScript, Tailwind 4, Vitest 5 with Testing Library, Playwright. No new dependency: `DecompressionStream("deflate-raw")` inflates.

**Spec:** `docs/superpowers/specs/2026-12-26-program-share-link-design.md` (§5, §8, §9, §11, §12). Lot 2 (the app) has its own plan.

## Global Constraints

- Branch `program-share-site`, one pull request, never `master`. No AI attribution in commits.
- English everywhere except text shown to the visitor. French text keeps « », and the site's wording (tutoiement).
- No new dependency in `site/package.json`.
- The fragment never leaves the browser: no request carries it, no event carries anything read from it, `document.title` stays generic.
- Reading never throws: every failure ends in an outcome.
- Limits, the same as the app's: address at most 8,000 characters; inflated JSON at most 100,000 bytes; 1 to 20 days; at most 30 exercises a day, 40 custom exercises, 10 set targets per exercise; names cut at 80 characters.
- Addresses: `https://pulserecovery.app/p#v1.<data>`, `https://pulserecovery.app/en/p#v1.<data>`, `fr.seonay.pulse://program#v1.<data>`.
- Associated domain: app identifier `UP9NVJDBKA.fr.seonay.pulse`, paths `/p` and `/en/p` only.
- The site only displays: it never drops an exercise or a day, shows the numbers as written, and labels what it does not know.
- Checks before the pull request: `cd site && npm run lint && npm run typecheck && npm test && npm run build`. `npm run e2e` is run by hand.

## Review Focus

1. A link cut short by a message length limit or a bad copy: the page says the link is incomplete, and nothing is thrown (Task 4).
2. The fragment changes while the page is open (a second link pasted in the same tab, back and forward): the page reads the new one (Task 6).
3. A week with no training day, or a day that no weekday schedules: the days are still listed, and the page does not print « 0 séance par semaine » (Tasks 5 and 6).
4. A browser without raw DEFLATE: « Ouvre ce lien sur ton iPhone. » and the badge, never an empty page (Tasks 4 and 6).
5. Names with accents, emoji, line breaks or direction overrides: decoded as UTF-8, cleaned and cut at 80 without breaking the page (Task 4).

---

### Task 1: The audience script never sees the fragment, and can load without error reports

**Files:**
- Modify: `site/src/lib/config.ts` (`umamiScriptAttributes`), `site/src/components/SiteDocument.tsx`
- Test: `site/src/lib/config.test.ts`, `site/src/components/SiteDocument.test.tsx` (new)

**Interfaces:**
- Produces: `umamiScriptAttributes(siteUrl: string, options?: { errorReports?: boolean }): Record<string, string>`; `SiteDocument({ locale, errorReports = true, children })`.

- [ ] **Step 1: Failing tests.** In `config.test.ts`: the default attributes equal `{ "data-website-id", "data-domains": "pulserecovery.app", "data-exclude-hash": "true", "data-performance": "true", "data-errors": "true" }`; with `{ errorReports: false }` the result has no `data-errors` key and keeps `data-exclude-hash`. In `SiteDocument.test.tsx` (mock `next/font/google`, stub `VERCEL_ENV=production`): the script element found in the tree returned by `SiteDocument({ locale: "fr", children: null })` carries `data-errors` and `data-exclude-hash`; with `errorReports: false` it carries `data-exclude-hash` and no `data-errors`; without `VERCEL_ENV=production` there is no script.
- [ ] **Step 2:** Run `npx vitest run src/lib/config.test.ts src/components/SiteDocument.test.tsx`: FAIL.
- [ ] **Step 3:** Implement. `data-exclude-hash` is set for every page; `data-errors` only when `errorReports` is true.
- [ ] **Step 4:** Same command: PASS.
- [ ] **Step 5:** Commit `Keep the fragment out of the audience script`.

### Task 2: The associated domain file

**Files:**
- Create: `site/src/app/.well-known/apple-app-site-association/route.ts`
- Modify: `site/src/lib/config.ts`, `site/src/lib/i18n.ts`
- Test: `site/src/lib/associated-domain.test.ts` (new)

**Interfaces:**
- Produces: `APPLE_APP_ID = "UP9NVJDBKA.fr.seonay.pulse"` and `APP_URL_SCHEME = "fr.seonay.pulse"` in `config.ts`; `SHARED_PROGRAM_PATH: Record<Locale, string> = { fr: "/p", en: "/en/p" }` in `i18n.ts`; `GET(): Response` in the route.

- [ ] **Step 1: Failing test.** `GET()` answers 200 with `content-type` exactly `application/json`, and a body equal to `{ applinks: { details: [{ appIDs: ["UP9NVJDBKA.fr.seonay.pulse"], components: [{ "/": "/p" }, { "/": "/en/p" }] }] } }`. A second test reads `Pulse.xcodeproj/project.pbxproj` and checks that the team and the bundle identifier of the app target are the two halves of `APPLE_APP_ID`.
- [ ] **Step 2:** Run it: FAIL (module not found).
- [ ] **Step 3:** Implement the route as `version.txt/route.ts` does, building the components from `SHARED_PROGRAM_PATH`.
- [ ] **Step 4:** PASS. After `npm run build`, the route is listed as static (checked again in Task 8 with `curl`).
- [ ] **Step 5:** Commit `Serve the associated domain file for shared program links`.

### Task 3: A campaign of its own for the badge of the share pages

**Files:**
- Modify: `site/src/lib/config.ts`, `site/src/components/AppStoreBadge.tsx`, `site/src/components/sections/Nav.tsx`
- Test: `site/src/lib/config.test.ts`, `site/src/components/AppStoreBadge.test.tsx`

**Interfaces:**
- Produces: `type AppStoreCampaign = "site" | "shared-program"`; `appStoreCampaignUrl(locale: Locale, campaign?: AppStoreCampaign): string` (default `"site"`; the existing `APP_STORE_CAMPAIGN_URL*` constants keep their values); `AppStoreBadge` accepts `placement: … | "shared-program"` and `campaign?: AppStoreCampaign`; `Nav` accepts `campaign?: AppStoreCampaign` and hands it to its two badges.

- [ ] **Step 1: Failing tests.** `appStoreCampaignUrl("fr", "shared-program")` ends with `?pt=129703446&ct=shared-program&mt=8`; `appStoreCampaignUrl("en")` equals `APP_STORE_CAMPAIGN_URL_EN`. A badge with `placement="shared-program" campaign="shared-program"` links to the `ct=shared-program` address and carries `data-umami-event-placement="shared-program"`; a badge without `campaign` keeps `ct=site`.
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS (the whole `AppStoreBadge` and `config` suites).
- [ ] **Step 5:** Commit `Count App Store visits from shared program links apart`.

### Task 4: Reading a link

**Files:**
- Create: `site/src/lib/shared-program/program.ts`, `read.ts`, `testing.ts`, `fixtures.json`
- Test: `site/src/lib/shared-program/program.test.ts`, `read.test.ts`

**Interfaces:**
- Produces, in `program.ts`:
  ```ts
  export const SHARE_LIMITS = { addressLength: 8000, jsonBytes: 100_000, days: 20, exercisesPerDay: 30,
    customExercises: 40, setTargets: 10, nameLength: 80 } as const;
  export type SharedExerciseSource =
    | { kind: "catalog"; id: string } | { kind: "custom"; name: string; timed: boolean } | { kind: "unknown" };
  export type SharedExercise = { source: SharedExerciseSource; sets: number; repsMin: number; repsMax: number;
    targetRPE: number; restSeconds: number; supersetGroup: number | null; perSet: boolean };
  export type SharedIntervals = { warmupMinutes: number; repetitions: number;
    effort: { seconds: number } | { meters: number }; recoverySeconds: number; cooldownMinutes: number };
  export type SharedRun = { type: string; minutes: number | null; kilometers: number | null;
    intervals: SharedIntervals | null };
  export type SharedDay =
    | { kind: "strength"; name: string; exercises: SharedExercise[] } | { kind: "run"; name: string; run: SharedRun };
  export type SharedProgram = { name: string; week: (number | null)[]; days: SharedDay[] };
  export function parseSharedProgram(value: unknown): SharedProgram | null;
  export function cleanName(value: string): string;
  ```
- Produces, in `read.ts`:
  ```ts
  export type ShareLinkOutcome =
    | { kind: "program"; program: SharedProgram } | { kind: "newer" } | { kind: "unreadable" } | { kind: "unsupported" };
  /** `fragment` is what follows `#`; `addressLength` the length of the whole address. Never rejects. */
  export function readShareLink(fragment: string, addressLength: number): Promise<ShareLinkOutcome>;
  /** `fr.seonay.pulse://program#<fragment>`: the address the app opens from the page. */
  export function appLinkFor(fragment: string): string;
  ```
- Produces, in `testing.ts` (tests only): `fragmentFor(payload: unknown): Promise<string>` (`"v1." + base64url(deflate-raw(JSON))`), `EXAMPLE_PAYLOAD`, `EXAMPLE_FRAGMENT` (the link of spec §5.2).
- `fixtures.json`: `[{ name, fragment, outcome, program?: { name, days, sessionsPerWeek, exercises } }]`, the links both sides read: the spec example, the six bundled programs encoded from `Packages/PulseContent/…/Programs/*.json` in French, and literal bad fragments. Lot 2 reads the same file from Swift.

Rules `parseSharedProgram` applies (anything else in §5.4 is the app's):
- The value is an object. `n` is a string or absent; `w` has exactly 7 entries, each `null` or an integer, an index outside `d` becoming `null`; `d` has 1 to 20 objects; `c` is absent or an array of at most 40 objects.
- A day with an array `x` (at most 30 rows) is a strength day; otherwise a day with an object `r` is a run day; otherwise the link is unreadable.
- A row is an array of at least 6 elements: a string or an integer, three integers, a number, an integer; then optionally `null` or an integer, and `null` or an array of at most 10 pairs of integers. Extra elements are ignored. `perSet` is true when there are exactly as many pairs as sets.
- An integer exercise points into `c`: outside it, or to an entry without a name, the source is `unknown`. `td` is a boolean or absent.
- A run: `y` a string or absent (`""`), `m` an integer or absent, `km` a number or absent, `i` an object or absent, with integers `wu`, `n`, `es`, `em`, `rec`, `cd`; intervals are kept when `n` and exactly one of `es` and `em` are given.
- A value of the wrong type, or a limit exceeded, makes the whole link unreadable (`null`). Unknown keys are ignored.
- `cleanName`: control characters, line and paragraph separators and direction overrides (U+202A to U+202E, U+2066 to U+2069) become spaces; the result is trimmed and cut at 80 code points.

Rules `readShareLink` applies, in order: a fragment that does not match `^v(\d+)\.` is unreadable; a version above 1 is newer; a version below 1, or an address longer than 8,000 characters, is unreadable; the data must be base64url without padding; without `DecompressionStream("deflate-raw")` the outcome is unsupported; inflating stops as soon as 100,000 bytes are exceeded; the bytes must be valid UTF-8 and valid JSON; then `parseSharedProgram`.

- [ ] **Step 1: Failing tests for `parseSharedProgram`** (`program.test.ts`): the example payload gives the program of §5.2 (three days, week `[0, null, 1, null, 0, null, 2]`, the custom exercise by name, `perSet` on the last row, the run with 40 minutes); each rule above has one accepting and one refusing case; each limit is accepted at its value and refused one above; an unknown key and a ninth row element are ignored; a week index outside `d` becomes `null`; `cleanName("  Jour\n1\u202E ")` is `"Jour 1"`, and a name of 81 emoji is cut to 80 without half a pair.
- [ ] **Step 2:** FAIL. **Step 3:** Implement `program.ts`. **Step 4:** PASS.
- [ ] **Step 5: Failing tests for `readShareLink`** (`read.test.ts`, `// @vitest-environment node`): every entry of `fixtures.json` gives its outcome, and its program facts when it has some; `EXAMPLE_FRAGMENT` gives the same program as `parseSharedProgram(EXAMPLE_PAYLOAD)`; `""`, `"v1."`, `"v1.@@"`, `"v0.AAAA"`, `"V1.AAAA"`, `"v1"`, data that is not DEFLATE, DEFLATE of `"hello"`, of invalid UTF-8, of `[]` are unreadable; `"v2.x"` and `"v10.x"` are newer; a valid fragment with `addressLength` 8,001 is unreadable and with 8,000 is read; every prefix of `EXAMPLE_FRAGMENT` shorter than the whole is unreadable (Review Focus 1); 2 MB of zeros deflated is unreadable; with `DecompressionStream` stubbed away, or throwing on `"deflate-raw"`, the outcome is unsupported; a name with accents and emoji survives the round trip. No test may leave an unhandled rejection.
- [ ] **Step 6:** FAIL. **Step 7:** Implement `read.ts` and `testing.ts`, generate `fixtures.json`. **Step 8:** PASS.
- [ ] **Step 9:** Commit `Read a shared program from a link fragment`.

### Task 5: Exercise names and the words of the page

**Files:**
- Create: `site/scripts/exercise-names.mjs`, `site/src/lib/shared-program/exercise-names.json` (generated), `site/src/lib/shared-program/exercises.ts`, `site/src/lib/shared-program/text.ts`
- Modify: `site/package.json` (script `exercise-names`), `AGENTS.md` (the trap about adding an exercise)
- Test: `site/src/lib/shared-program/exercises.test.ts`, `text.test.ts`

**Interfaces:**
- Produces: `exerciseNames(catalog)` exported by the script, which writes the JSON file when run (`npm run exercise-names`); the file maps an identifier to `{ fr, en, timed? }`.
- Produces, in `exercises.ts`: `exerciseName(id: string, locale: Locale): string | null`, `isTimedExercise(id: string): boolean`.
- Produces, in `text.ts`:
  ```ts
  export function exerciseVolume(exercise: SharedExercise, timed: boolean, locale: Locale): string;
  export function runSummary(day: Extract<SharedDay, { kind: "run" }>, locale: Locale): string;
  export function supersetLabels(groups: (number | null)[]): (string | null)[];
  export function weekdaysOf(program: SharedProgram, dayIndex: number): number[]; // 0 is Monday
  export function scheduleLabel(weekdays: number[], locale: Locale): string;
  export function sessionsPerWeek(program: SharedProgram): number;
  export function sessionsPerWeekText(count: number, locale: Locale): string | null; // null for 0
  export function daysInWeekOrder(program: SharedProgram): number[];
  ```

The words follow the app (`TrainText+Routines.swift`, `SetDurationText`, `PulseIntervalText`, `SupersetLabel`, and their English in the string catalogs):
- Volume: `4 × 6–10`; equal bounds collapse (`3 × 8`); an inverted range is printed in order; `Par série · 8–12` / `Per set · 8–12` when `perSet`. Counted in time: `3 × 30–45 s`, `3 × 45 s`, `2 × 10–20 min` when both bounds are whole minutes.
- Run: the type (« Sortie facile » / "Easy run", « Fractionné » / "Intervals", « Sortie longue » / "Long run"), left out when the day already has that name, then the goal (`40 min`, `7,5 km` / `7.5 km`) or the blocks of guided intervals (`10 min + 6 × 400 m, récup 1 min 30 + 10 min`, English `recovery 1 min 30 s`); « Course » / "Run" when nothing is left or the type is unknown.
- Superset markers `A1`, `A2`, `B1`: consecutive rows of the same group, at least two.
- Schedule: « Lundi, vendredi » / "Monday, Friday"; « Hors semaine type » / "Not in the weekly plan" for a day no weekday schedules. Days are listed in the order of their first weekday, then the unscheduled ones in the order of the link.
- « 4 séances par semaine », « 1 séance par semaine » / "4 workouts per week", "1 workout per week".

- [ ] **Step 1: Failing tests.** `exercises.test.ts`: the committed JSON equals `exerciseNames` of `Packages/PulseContent/Sources/PulseContent/Resources/exercises.json` (the failure message says to run `npm run exercise-names`); it holds 107 entries, 14 of them timed; `exerciseName("bench-press-barbell", "en")` is `"Barbell Bench Press"`, an unknown identifier gives `null`; every catalog identifier used by the six bundled program fixtures has a name. `text.test.ts`: one case per line of the list above, in both languages, plus Review Focus 3 (a week of seven `null` gives `sessionsPerWeekText(0, …) === null` and every day « Hors semaine type »).
- [ ] **Step 2:** FAIL. **Step 3:** Implement, run `npm run exercise-names`. **Step 4:** PASS.
- [ ] **Step 5:** Add to the exercise trap of `AGENTS.md`: regenerate the site's exercise names (`cd site && npm run exercise-names`).
- [ ] **Step 6:** Commit `Name the exercises of a shared program as the app does`.

### Task 6: The two pages

**Files:**
- Create: `site/src/components/shared-program/copy.ts`, `useShareLink.ts`, `SharedProgramView.tsx`, `SharedProgramPage.tsx`; `site/src/lib/shared-program/metadata.ts`; `site/src/app/(fr-share)/layout.tsx`, `site/src/app/(fr-share)/p/page.tsx`, `site/src/app/(fr-share)/p/opengraph-image.tsx`; `site/src/app/(en-share)/layout.tsx`, `site/src/app/(en-share)/en/p/page.tsx`, `site/src/app/(en-share)/en/p/opengraph-image.tsx`
- Test: `site/src/components/shared-program/SharedProgramView.test.tsx`, `SharedProgramPage.test.tsx`; `site/src/lib/shared-program/metadata.test.ts`; `site/src/components/SiteDocument.test.tsx` (extended)

**Interfaces:**
- Consumes: Tasks 1 to 5.
- Produces: `useShareLink(): { fragment: string; outcome: ShareLinkOutcome | { kind: "loading" } }`; `SharedProgramView({ locale, fragment, outcome })`; `SharedProgramPage({ locale })` (client: `Nav`, the view, `Footer`); `sharedProgramMetadata(locale): Metadata`.

Behaviour (spec §8):
- Always: the heading, the badge (`placement="shared-program"`, `campaign="shared-program"`), the line about tapping the link again after installing. The `Nav` badges use the same campaign.
- A program: its name (« Programme reçu » / "Received program" when empty) and the sessions per week; « J'ai déjà Pulse : ouvrir le programme » to `appLinkFor(fragment)` with « Rien ne s'ouvre ? Mets Pulse à jour. »; the days in week order, each with its schedule and name (« Séance » / "Workout" when empty), its exercises (name, superset marker, volume) or its run; « Autre exercice » / "Other exercise" for an unknown identifier or source; the note that the program is written in the link.
- Newer and unsupported keep the link to the app; unreadable does not. Loading shows the page without a program and without a message.
- The language link of `Nav` and `Footer` goes to the other page with the same fragment.
- The app link carries no `data-umami-event`: the audience script would delay the navigation, and nothing about it is counted.
- Metadata: a generic title and description, `robots: { index: false }`, a generic share card. The pages are not in `sitemap.ts`.
- The two root layouts are `<SiteDocument locale errorReports={false}>` with `rootMetadata(locale)`.

- [ ] **Step 1: Failing tests.** View, both languages: the example program shows its name, `4 séances par semaine`, the heading « Lundi, vendredi · Haut », `Développé couché à la barre` with `4 × 6–10`, `Tirage maison` with `3 × 10–15`, the run line, the App Store link with `ct=shared-program`, and the app link `fr.seonay.pulse://program#` followed by the fragment; an unknown identifier prints « Autre exercice »; a timed exercise prints seconds; each of newer, unreadable, unsupported and loading shows its text (or none) and the badge; unreadable has no app link; names are text (a name `<img src=x onerror=alert(1)>` appears verbatim and creates no element). Page: with `location.hash` set to the example, the program appears, the language links end with the same fragment, and `document.title` is unchanged; changing the hash to `#v2.x` then shows the newer message (Review Focus 2); with `DecompressionStream` stubbed away, « Ouvre ce lien sur ton iPhone. » (Review Focus 4). Metadata: `robots.index` is false, the titles are « Un programme partagé » and "A shared program", and no entry of `sitemap()` ends with `/p`. Layouts: both pass `errorReports={false}`.
- [ ] **Step 2:** FAIL. **Step 3:** Implement, in the site's design system (`Nav`, `Grain`, the display type of the annex pages, cards of `bg-card`). **Step 4:** PASS.
- [ ] **Step 5:** `npm run build`: `/p` and `/en/p` are listed as static.
- [ ] **Step 6:** Commit `Show a shared program on /p and /en/p`.

### Task 7: The privacy paragraph and the notes

**Files:**
- Modify: `docs/confidentialite/index.html`, `docs/confidentialite/en/index.html`, `site/README.md`, `docs/superpowers/specs/2026-12-26-program-share-link-design.md` (status line)

- [ ] **Step 1:** Add a section « Un programme partagé par lien » / "A program shared by link" after « Où vivent tes données »: the link contains the program (days, exercises including the ones created, sets, reps, RPE and rest) and nothing else; it is not sent to Pulse nor kept by Pulse; whoever has the link can read it; the page that shows it reads it in the browser. Update both « Mise à jour » lines.
- [ ] **Step 2:** `site/README.md`: one bullet on the share pages (where the reader is, why the pages have their own root layouts, `npm run exercise-names`). Spec: status « approved by the maintainer on 2026-12-26 ».
- [ ] **Step 3:** `npm test` (the tests that read `docs/` still pass). Commit `Say what a shared program link contains in the privacy policy`.

### Task 8: End-to-end check and the pull request

**Files:**
- Create: `site/e2e/shared-program.spec.ts`

- [ ] **Step 1:** Write the spec: `/p#<example>` shows « Haut / Bas » and the app link; `/en/p#<example>` is in English; the language link keeps the fragment; `/p` alone shows the unreadable text; `/.well-known/apple-app-site-association` answers 200 as `application/json` with the app identifier; no request leaves the page for another origin, and none carries the fragment; the page does not scroll sideways at 360 px with the longest fixture.
- [ ] **Step 2:** `npm run e2e`: PASS (the new spec and the existing one).
- [ ] **Step 3:** `npm run lint && npm run typecheck && npm test && npm run build`: all green. Look at both pages and the share card in a browser at phone and desktop width.
- [ ] **Step 4:** Commit `Check the shared program pages end to end`, push `git push origin program-share-site`, open the pull request (what changed and why, « Manual steps for the maintainer », « To check on iPhone »), link it. Stop at green and mergeable.
