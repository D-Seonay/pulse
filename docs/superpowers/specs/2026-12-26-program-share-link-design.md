# Sharing a program by link: design

- Date: 2026-12-26
- Issue: #368
- Status: approved by the maintainer on 2026-12-26.
- Measured on `master` at `1360ddde`.

## 1. Intent

A program built in Pulse cannot leave the iPhone it was built on. The maintainer wants a program to travel as a link, so
that a coach or a training partner who sends theirs brings one more person to Pulse.

The reason is acquisition. On 2026-12-24 the app had 8 first-time downloads since launch. Every other idea on the list of
2026-12-26 improves the app for people who already have it; this one is the only one that brings new people in.
A choice that makes the link nicer for existing users but weaker at bringing a newcomer to the App Store is the wrong choice.

## 2. Goals, non-goals, anti-goals

**Goals**

1. From « Mon programme », the user shares the active program as a link, through the iOS share sheet.
2. Someone who has Pulse taps the link, sees the program, and adds it in one tap.
3. Someone who does not have Pulse lands on a page of the site that shows the program and the App Store badge.
4. The maintainer can count how often this happens: shares, opened links, imports, badge clicks, installs.

**Non-goals** (for this version)

- Sharing a single routine, or a program that is not the active one.
- Sharing the block (its dates belong to the sender), loads, history, exercise notes or settings.
- Adapting the received program to the receiver's equipment or pains: it is copied as the sender built it.
- Handing the program to a fresh install without a second tap on the link.
- A QR code, a short link, a Smart App Banner, offering the received program inside the onboarding's program step.

**Anti-goals** (the feature is a failure if any of these happens, even if it works)

- A server, an account, or anything stored online by Seonay. Pulse has none and says so.
- The content of a program reaching any server, including the site's own audience measurement.
- A link that can break the app: untrusted input must never crash, hang or corrupt the receiver's data.
- A received program silently replacing the receiver's own.

## 3. Constraints

From `AGENTS.md`:

- No simulator and no device locally. `make lint`, `make test-packages`, `make build-app`, `make build-release` and the
  site's `npm` checks are the local verification. Universal links can only be checked on the maintainer's iPhone.
- English only in code, comments, tests, commits, pull requests and documentation. French only in user-facing strings,
  with an English translation for every key.
- Never commit to `master`, one branch and one pull request per lot, never merge without the maintainer's go.
- Analytics event names never change meaning once shipped, and `docs/analytics.md` follows the catalog.
- No change to the data model is needed, so no schema version and no CloudKit deployment.

Found while reading the code and the live site:

- **The site's audience script records the fragment.** The Umami tracker served at `stats.seonay.eu/insight.js`
  (read on 2026-12-26) sends the full address, fragment included, unless its tag carries `data-exclude-hash="true"`.
  `umamiScriptAttributes` in `site/src/lib/config.ts` does not set it. Without a fix, every opened link would send
  the program to the statistics server.
- **The same script has two more channels.** It sends `document.title` with every page view. And with
  `data-errors="true"`, which the site sets, it posts every uncaught error and unhandled promise rejection with its
  message and its stack: a message can quote the text being parsed (« Unexpected token 'H', "Haut / Bas"... is not
  valid JSON »). The script offers a `data-before-send` hook that can drop a report.
- **The app has no associated domain.** `Pulse/Pulse.entitlements` has no `com.apple.developer.associated-domains`, and
  `https://pulserecovery.app/.well-known/apple-app-site-association` answers 404. Both are needed for a tap on a link to
  open the app.
- `www.pulserecovery.app` redirects (308) to `pulserecovery.app`: links use the apex host only.
- `/p` and `/en/p` are free on the site (404 today).
- The app opens links in one place: `.onOpenURL` in `Pulse/Root/AppRootView.swift`, which only knows
  `fr.seonay.pulse://<name>` links (`AppLink`). `AppRouter` keeps requests that arrive before the tabs exist and
  forgets them when onboarding ends (`dropPendingRequests`).
- `NSData.compressed(using: .zlib)` produces raw DEFLATE (RFC 1951), and reads it back. Checked both ways against
  another implementation on 2026-12-26. It is Foundation only, so it runs in `swift test` on macOS.
- The App Store cannot pass anything to a fresh install without a server. After installing, the newcomer has to tap
  the link again.

## 4. Approaches

| | Approach | Trade-off |
| :--- | :--- | :--- |
| **A** | **The program is written in the link itself, after the `#`.** A universal link to `pulserecovery.app`; the site shows the program to those who do not have the app. | No server. The link is long (441 to 633 characters for the six bundled programs). Needs an associated domain and a site page. |
| B | A file sent through the share sheet. | Simple, no site work. Someone without Pulse cannot open it and never sees the App Store: it defeats the reason for the feature. |
| C | A short link to a program stored on a server. | Short and pretty. Needs a server and stores user content online: ruled out by the project's principles. |
| D | A `fr.seonay.pulse://` link only. | No site work. Most messaging apps do not make it tappable, and nothing happens without the app. |

**The maintainer picked A on 2026-12-26**, after reading the consequences: a link of a few hundred characters, the fix to
the audience script, and the second tap after installing.

A fragment is the only part of an address the browser never sends to the server. A query string would be shorter to
explain and survives more redirectors, but it reaches Vercel's logs: it is not used.

## 5. The link

### 5.1 Addresses

| Address | Use |
| :--- | :--- |
| `https://pulserecovery.app/p#v1.<data>` | What the app shares when it runs in French. |
| `https://pulserecovery.app/en/p#v1.<data>` | What the app shares when it runs in English. |
| `fr.seonay.pulse://program#v1.<data>` | The « J'ai déjà Pulse » button of the site page. Never shared by the app. |

The app reads the three the same way. The page language follows the path, like the rest of the site.

`<data>` is the JSON below, encoded as UTF-8, compressed with raw DEFLATE (RFC 1951), then written in base64url
(RFC 4648 §5) without padding. `v1.` is the format version.

Two encoders may produce different bytes for the same program. Tests compare decoded programs, never encoded strings.

### 5.2 Content (version 1)

```json
{
  "n": "Haut / Bas",
  "w": [0, null, 1, null, 0, null, 2],
  "d": [
    { "n": "Haut", "x": [["bench-press-barbell", 4, 6, 10, 8, 120], [0, 3, 10, 15, 8.5, 60]] },
    { "n": "Bas", "x": [["push-up", 3, 8, 12, 8, 90, null, [[10, 12], [8, 10], [8, 10]]]] },
    { "n": "Footing", "r": { "y": "easy", "m": 40 } }
  ],
  "c": [
    { "n": "Tirage maison", "pm": "lats", "sm": ["biceps"], "eq": "cable", "pa": "verticalPull", "rg": "upper",
      "inc": 2.5, "rs": 90, "co": true }
  ]
}
```

This example is the link
`https://pulserecovery.app/p#v1.RU9BTsMwEPxKtOcNOKGtio89II4cuEU-OMZKI7mOsWOgivJ3xkopF69nd2Z2diFPkl51nqvH6qQTMX2T7AT77Bw3W7mhVjF9YLjcNWD_oNFRb7051yHalOpex946R7zjAzeCj9y0QjE8nwps9nx82PNBKLXyZrXt3ZxCTuc6BwK5CPE839Z3XVEjRIeB-Cvq3-ZlmubRD7CKJBe6omV1ugJfSO7EuiK_ued_H6MebHXRY5o8OAEkcnouURL-OGo0NiSCyn5iZnTvbCFqgC8b59Fo95bLpRQH9HIINgKMHlta3EgxkUR8MhPJOWa7qvUX`
(generated outside the app, to be kept as a first test fixture).

| Key | Meaning |
| :--- | :--- |
| `n` | Program name. |
| `w` | The typical week: exactly 7 entries, Monday to Sunday. `null` is a rest day, a number is an index into `d`. A day may appear several times or not at all (a day outside the week). |
| `d` | The days, in order. A strength day has `x`; a run day has `r`. |
| `d[].n` | Day name. |
| `d[].x` | The exercises of a strength day, in order (may be empty). Each is a row `[exercise, sets, repsMin, repsMax, targetRPE, restSeconds, supersetGroup, setTargets]`. The last two are optional and may be left out; `supersetGroup` is `null` when only `setTargets` is given. `exercise` is a string (an exercise identifier of `PulseContent`) or a number (an index into `c`). `setTargets` is a list of `[repsMin, repsMax]`, one per set. For an exercise counted in time, the reps are seconds, as in `RoutineExercise`. |
| `d[].r` | A run day: `y` is the `RunType` raw value (`easy`, `intervals`, `long`); `m` the target in minutes or `km` the target in kilometers, at most one of the two; `i` the guided intervals of an `intervals` run. |
| `d[].r.i` | `wu` warm-up minutes, `n` repetitions, `es` effort in seconds or `em` effort in meters (exactly one), `rec` recovery seconds, `cd` cool-down minutes: the fields of `IntervalWorkout`. |
| `c` | The custom exercises the program uses, and only those (left out when there are none). Keys: `n` name, `pm` primary muscle, `sm` secondary muscles, `eq` equipment, `pa` movement pattern, `rg` body region, `un` unilateral, `inc` default increment in kg, `rs` default rest in seconds, `lk` load kind, `co` compound, `td` counted in time. Enum values are the Swift raw values (`Muscle`, `Equipment`, `MovementPattern`, `BodyRegion`, `LoadKind`). `sm` defaults to empty, `un`, `co` and `td` to false, `lk` to `external`; a default may be left out. |

Not in the link: identifiers of the sender's data, the block, `templateID`, loads, history, notes, exercise settings,
anything read from Apple Health, anything about the sender.

### 5.3 Limits

The same constants on both sides (the app and the site):

- The whole address the app shares is at most 8,000 characters: the app refuses to share a larger program and says
  so. A reader cannot rely on the address it was opened with, which changes with the page, its language and what an
  app adds before the `#`: it measures the fragment alone (what follows `#`, `v1.` included) and rejects one longer
  than 8,000 characters before decoding it.
- The decompressed JSON is at most 100,000 bytes.
- 1 to 20 days, at most 30 exercises a day, at most 40 custom exercises, at most 10 set targets per exercise.
- A name (program, day, custom exercise) is cut at 80 characters when read; line breaks and control characters become
  spaces. A character is a Unicode code point here, and the exact steps are in §5.4. An empty program or day name
  gets a default (« Programme reçu », « Séance »); a custom exercise without a name is dropped like an unreadable
  exercise.

### 5.4 Reading a link

Three outcomes: a program (with notices), a link from a newer version, an unreadable link.

- **Newer version**: the fragment starts with `v` and a number above 1.
- **Unreadable**: anything else that is not a valid version 1 link: no fragment, bad base64, bad DEFLATE, not JSON,
  a wrong type, a limit exceeded, a week that does not have 7 entries, or no day left after the rules below.
  A key this version does not know, or an extra element at the end of an exercise row, is ignored and does not make
  the link unreadable: a later version can add a field without becoming `v2`.
- **A program**, after these repairs, each applied without failing the whole link:
  - Numbers are brought back into the editor's bounds (`RoutineRules`: sets 1 to 10, reps 1 to 30 or 5 to 5,400 s for
    an exercise counted in time, RPE 6 to 10 by 0.5, rest 0 to 300 s by 15) and the intervals into `IntervalWorkout`'s
    ranges. An inverted range is put in order.
  - `setTargets` are kept only when there is exactly one per set.
  - A superset group the editor would refuse (one exercise alone, or more than `RoutineEditor.maxSupersetSize`) is
    dissolved: its exercises stay, ungrouped.
  - An exercise this version cannot represent is dropped and counted: an unknown catalog identifier, an index outside
    `c`, a custom exercise with an unknown enum value.
  - A run day with an unknown type is dropped and counted. Week entries that point to a dropped day, or outside `d`,
    become rest days.

The app applies all of it. The site page only displays: it applies the limits and the structural checks, shows the
numbers as written, and labels an identifier it does not know « Autre exercice ».

Reading never throws: on both sides every failure ends in one of the three outcomes.

**What the two readers do the same way.** The links of `site/src/lib/shared-program/fixtures.json` are the
reference: a reader is right when it gives each of them its outcome and, for a program, its name, its number of days,
its training days in the week and its number of exercises. They were written with the site page (lot 1) and settle
what the text above leaves open:

- **Names**, in this order. Every control character (Unicode category Cc), line or paragraph separator (U+2028,
  U+2029) and direction embedding, override or isolate (U+202A to U+202E, U+2066 to U+2069) becomes a space. The name
  is trimmed. It is cut at 80 code points (Unicode scalars: not grapheme clusters and not UTF-16 units, so an emoji
  made of several code points can be cut). Its end is trimmed again. Trimming removes what JavaScript's `trim`
  removes: the space separators (category Zs, the no-break space among them) and U+FEFF, which Swift's
  `.whitespacesAndNewlines` leaves in place. Every other format character stays: the zero-width joiner of an emoji is
  one, and Swift's `CharacterSet.controlCharacters` would remove it.
- **Length.** The limit is on the fragment as the address writes it, without percent-decoding. No valid link has a
  fragment of exactly 8,000 characters, since base64 never leaves a single character over: the longest is 7,999.
- **`null`** reads as a key left out, wherever a key may be left out.

A link written by hand shows a few more choices of the site reader, which no fixture pins. The version is the digits
between `v` and the first dot, read as a number: `v01.` is version 1. A whole number is a JSON number with a whole
value, however it is written (`3`, `3.0`, `3e0`), up to 2^53 − 1. When an object has the same key twice, the last one
counts. A byte order mark before the JSON, or white space around it, is accepted. The `r` of a day is checked even
when the day has `x`. Bytes after the end of the DEFLATE stream make the link unreadable in a browser (Chromium and
WebKit, checked on 2026-12-27); Node, where the tests of the site run, ignores them.

## 6. Sending (app)

In « Mon programme » (`ProgramEditorView`), the active program section gets a row **« Partager le programme »**.
It opens the iOS share sheet (`ShareLink`) with the link, the program name as subject, and the message
« Mon programme « <name> » sur Pulse ».

Under the row, one line: « Le lien contient ton programme : jours, exercices, séries et repos. Toute personne qui a le
lien peut le lire. »

The row is disabled when the program has no day. When the program is too large for a link (§5.3), the row is disabled
and says why.

## 7. Receiving with Pulse (app)

### 7.1 Opening

`.onOpenURL` receives universal links and `fr.seonay.pulse://` links alike. A program link sets a request on
`AppRouter`, and the tabs present a sheet for it, the way `weekReview` works today.

- Before the tabs exist (loading, onboarding), the request is kept. Unlike the other pending requests, it survives
  `dropPendingRequests`: a newcomer who taps the link during onboarding gets the sheet when onboarding ends. It lives
  in memory only.
- While a live session, a run or a past-session entry covers the screen, the sheet waits until that screen closes.
  A link never interrupts a workout.
- A new link replaces a request that has not been shown yet.

### 7.2 The sheet

```
┌────────────────────────────────────────┐
│ Programme reçu                  Fermer │
│                                        │
│ Haut / Bas                             │
│ 4 séances par semaine                  │
│                                        │
│ Lun Haut   Mar Repos   Mer Bas   …     │
│                                        │
│ HAUT                                   │
│ Développé couché barre       4 × 6–10  │
│ Tirage maison                3 × 10–15 │
│ BAS                                    │
│ Pompes                       3 × 8–12  │
│ FOOTING                                │
│ Endurance · 40 min                     │
│                                        │
│ 1 exercice créé par l'expéditeur sera  │
│ ajouté à tes exercices.                │
│                                        │
│ [       En faire mon programme       ] │
│  Ton programme actuel reste dans tes   │
│  programmes.                           │
│ [       Ajouter sans l'activer       ] │
└────────────────────────────────────────┘
```

- Exercise names come from the receiver's catalog, in the receiver's language. Program and day names are the sender's.
- Notices, when they apply: custom exercises that will be created; exercises or days that were dropped
  (« 1 exercice inconnu de cette version n'est pas repris. Mets Pulse à jour pour l'avoir. »).
- A link from a newer version: « Ce lien a été créé avec une version plus récente de Pulse. Mets l'app à jour pour
  l'ouvrir. » An unreadable link: « Ce lien de programme est incomplet ou abîmé. Demande à la personne de te le
  renvoyer. » Both with « Fermer » only.

### 7.3 Adding

- A new `Program` is saved: fresh identifiers, no `templateID`, no block, not archived, `sessionsPerWeek` equal to the
  number of training days in the week. Nothing is adapted to the receiver's equipment or pains.
- Custom exercises: one that matches a non-archived custom exercise of the receiver by name (case and accents
  ignored) is reused, but only when both are counted the same way (reps, or time). Otherwise the sender's exercise is
  created: 30 to 60 seconds must never turn into 30 to 60 reps. The notice counts the exercises really created.
- **« En faire mon programme »** saves, then makes the program active, as adopting a template does today
  (`ProgramEditorModel.adopt`): the previous program stays in « Autres programmes ». The sheet closes on the
  « Séance » tab.
- **« Ajouter sans l'activer »** saves only. The sheet confirms before it closes.
- The other tabs reload (`onDataChanged`).
- A failed save shows an error in the sheet and changes nothing visible. Custom exercises created just before a failed
  program save may remain: acceptable.

Tapping one's own link works like any other: it adds a copy.

## 8. Receiving without Pulse (site)

Two pages, `/p` (French) and `/en/p` (English), in the site's two route groups. The page reads the fragment in the
browser and renders the program. Nothing is fetched with it.

```
Pulse                                         FR | EN

Un programme partagé avec toi
Haut / Bas · 4 séances par semaine

[ Télécharger dans l'App Store ]
Après l'installation, touche à nouveau le lien reçu pour ajouter ce programme.
J'ai déjà Pulse : ouvrir le programme
Rien ne s'ouvre ? Mets Pulse à jour.

Lundi · Haut
  Développé couché barre        4 × 6–10
  Tirage maison                 3 × 10–15
Mercredi · Bas
  Pompes                        3 × 8–12
Dimanche · Footing
  Endurance · 40 min

Ce programme est écrit dans le lien lui-même. Pulse ne le reçoit pas et ne le garde nulle part.
```

- The badge is the existing `AppStoreBadge`, with a new placement `shared-program` and its own App Store campaign
  token, `ct=shared-program`, so installs that come from a shared link are counted apart from `ct=site`.
- « J'ai déjà Pulse » opens `fr.seonay.pulse://program#<same fragment>`: it covers an in-app browser, a link pasted in
  Safari, and anyone who installed the app after landing here.
- The language switch keeps the fragment.
- Without a readable fragment: a short explanation and the badge. In a browser without `DecompressionStream`: « Ouvre
  ce lien sur ton iPhone. » and the badge.
- Exercise names come from a file generated from `Packages/PulseContent/…/exercises.json` (identifier, French name,
  English name, and whether the exercise is counted in time), kept inside `site/`. A check fails when it is out of date.
- An exercise counted in time is printed as the app prints it (`TrainText.routineExerciseSummary`): 14 of the 107
  catalog exercises are, and four of the six bundled programs contain one. « Gainage 3 × 30–45 » without a unit would
  read as reps.
- The pages are `noindex`, absent from the sitemap, and carry generic metadata and a generic Open Graph image: a link
  preview never shows the program, since the server never sees it.
- The page title stays generic and never takes the program name: the audience script sends it.
- The pages name no address for themselves: no canonical link, no `hreflang` alternate, no `og:url`. The server can
  only write the address without its fragment, and Safari shares the canonical address of a page in place of the one
  in the address bar: the person it is sent to would open the page without the program.
- Nothing on the page writes another fragment in the address: the skip link of the nav moves the focus to the content
  without its jump to `#contenu`, which would replace the program.
- Safari's Smart App Banner is left out of the two pages: its « Ouvrir » button would open the app without the
  program, and its installs would not count in `ct=shared-program`.
- Names from the link are rendered as text only.

## 9. Site plumbing

- **Associated domain file**: `https://pulserecovery.app/.well-known/apple-app-site-association`, status 200,
  `Content-Type: application/json`, no redirect:

  ```json
  { "applinks": { "details": [ { "appIDs": ["UP9NVJDBKA.fr.seonay.pulse"],
      "components": [ { "/": "/p" }, { "/": "/en/p" } ] } ] } }
  ```

  Only these two paths open the app; every other page of the site keeps opening in the browser.
- **Audience script**: add `data-exclude-hash` set to `true` to `umamiScriptAttributes`, for every page. The
  page view of `/p` is still counted, without the program. No event carries the fragment or anything read from it.
- **Error reports**: on `/p` and `/en/p`, the audience script sends no error report at all. This is guaranteed by how
  the script is loaded or filtered there, and covered by a test; the reader catching its own failures (§5.4) is a second
  line, not the guarantee. Error reports stay on for the rest of the site.
- **Privacy pages** (`docs/confidentialite/`, French and English): one section. A shared link contains the
  program; it is not sent to Pulse or stored by Pulse; whoever has the link can read it. The page that shows it
  measures its audience like the rest of the site, without error reports and with nothing from the program.

## 10. App plumbing

- `Pulse/Pulse.entitlements`: `com.apple.developer.associated-domains` with `applinks:pulserecovery.app`. The
  widgets target is not concerned.
- The codec and the import are testable with `swift test` on macOS: Foundation only, no UIKit.
- Strings in the feature's string catalog, French source, English translation.
- Three analytics events, added to the catalog and to `docs/analytics.md`:

  | Event | When | Data |
  | :--- | :--- | :--- |
  | `program-shared` | « Partager le programme » is tapped. | none |
  | `program-link-opened` | The app reads a program link. | `result`: `ok`, `invalid` or `newer` |
  | `program-imported` | A received program is saved. | `activated`: true or false |

  None carries a name, a count or anything from the program.
- `docs/app-store/fiche.md`: the feature in the « Nouveautés » of the version that ships it. App Privacy does not
  change: nothing is collected.

## 11. Rollout

Two lots, two pull requests, in this order.

1. **Site** (branch `program-share-site`): this document, the two pages, the reader, the fixtures, the exercise
   names, the associated domain file, the audience script attribute, the privacy paragraph. Once merged, Vercel
   deploys it. Then check that the associated domain file is served, and that Apple's cache has it
   (`https://app-site-association.cdn-apple.com/a/v1/pulserecovery.app`).
2. **App** (branch `program-share-app`): the codec, the share row, the sheet, the import, the link handling, the
   entitlement, the events, the strings, the listing notes. A TestFlight build is uploaded once the site is live:
   iOS reads the associated domain file when the app is installed or updated. This lot also adds to `site/` the test
   where the site's reader reads links produced by the Swift encoder, which does not exist in lot 1.

The site goes first because a tap on a link can only open the app once the file is live, and because a page that
nobody links to yet is harmless.

**Manual steps for the maintainer**

- Merge lot 1 before testing lot 2 on the iPhone.
- Once lot 1 is deployed, `curl -sI https://pulserecovery.app/.well-known/apple-app-site-association` answers 200
  with `content-type: application/json` and no `location`.
- After each upgrade of the Umami server, open `https://pulserecovery.app/p#<a link>` with the network inspector of
  a browser and check that no request to `stats.seonay.eu` holds anything that follows the `#`: the whole design
  rests on `data-exclude-hash`.
- Publish no `/p#…` link before the App Store version that reads them is out: until then the page shows the program,
  and « J'ai déjà Pulse » opens an app that does nothing with it.
- If the archive fails on signing, turn on « Associated Domains » for the app identifier in the developer account.
  The archive runs with automatic signing and `-allowProvisioningUpdates`, which normally does it.

**To check on iPhone**

- A link tapped in Messages, Notes and WhatsApp opens Pulse on the sheet, app running and app closed.
- A link tapped during onboarding shows the sheet when onboarding ends.
- A link tapped during a live session shows the sheet after the session screen closes.
- « J'ai déjà Pulse » on the site page, in Safari, opens the sheet.
- Both buttons of the sheet; custom exercises created once and reused on a second import.
- The share sheet shows the link and the message.
- On the site page in Safari, the share sheet (« Copier », Messages) gives the whole address, program included, and
  the copy opens the program.
- The site page in the browser of another app (Instagram, WhatsApp): the program shows and « J'ai déjà Pulse » opens
  the app.
- With VoiceOver or a keyboard on the site page, « Aller au contenu » leads to the program and leaves it in place.

## 12. Tests

- Package tests: every bundled program encodes and decodes back to the same program; the 6-day program's link stays
  under 700 characters (633 measured); each limit and each repair of §5.4; the three outcomes; the three address forms;
  the import (week mapping, custom exercise reuse, activation, nothing adapted).
- Site tests: the reader on the fixtures, each page state, the exercise names check, the badge's campaign token, the
  audience script attributes, the associated domain file (status, content type, content).
- Both sides read the same fixture links, and a link produced by the Swift encoder is read by the site's reader in a test.
- Router behaviour (pending request, waiting behind a session) is app-hosted: it runs in CI only.

## 13. Calls made by the author, for the maintainer to check

1. Two pages (`/p`, `/en/p`), chosen by the sender's app language.
2. Only the active program is shared, as a whole. No single routine in this version.
3. The block, loads, notes and settings do not travel.
4. Custom exercises travel, and are reused by name on arrival.
5. The received program is copied as is, with no adaptation to equipment or pains.
6. Two buttons: activate (the main one), or add without activating.
7. A link kept through onboarding; a link that waits behind a workout.
8. An exercise the receiver's version does not know is dropped with a notice, rather than failing the link.
9. `data-exclude-hash` on every page of the site, not only on `/p`.
10. Campaign token `shared-program` and three app events without content.
11. Two lots, site first.
12. A privacy paragraph on the public pages, and one line under the share row.
13. The limits of §5.3.

Settled after an independent read of this document on 2026-12-26:

14. No error report is sent from the two share pages, and their title stays generic.
15. The exercise names file also says which exercises are counted in time, so the page prints seconds as the app does.
16. A received custom exercise is reused by name only when it is counted the same way.
17. Unknown keys in a version 1 link are ignored.

Settled while building the site page (lot 1), after an independent read of its code on 2026-12-27:

18. A reader measures the fragment, not the whole address, against the 8,000 characters (§5.3).
19. A name is cut at 80 code points; what is turned into a space and what is trimmed is listed in §5.4.
20. The two pages name no canonical address and leave out Safari's Smart App Banner (§8).
21. The privacy section says how the page that shows a program is measured (§9).

Settled while building the app (lot 2), on 2026-12-27:

22. A program without a day has no link: the share row is off and says « Ajoute une routine ou une course pour
    partager ce programme. » One too large for a link says so, and what to remove (§6).
23. The app reads the three addresses of §5.1 whatever the case of the scheme and of the host, with a query before the
    `#` and with one slash at the end of the path. `fr.seonay.pulse://program` takes no path.
24. On links only a hand can write, the app's reader and the site's differ in five ways (§5.4): of two identical keys
    the app keeps the first and the site the last; the app accepts a comma before a closing bracket and bytes after the
    DEFLATE stream; it refuses a JSON nested deeper than 512 levels or holding a number too large for a `Double`.
    Matching them needs a JSON parser of our own, and no app writes such a link.
25. In a custom exercise, a rest that is not a whole number and an increment that is not a number read as left out,
    and `un` and `co` are true only for a JSON `true`. The site reads none of these keys: a wrong type must not make a
    link readable on one side only.
26. What the sender's app leaves out: the rows of a custom exercise that no longer exists, or whose name is empty once
    cleaned. A custom exercise that is archived but still in a routine travels.
27. What the receiver's app repairs beyond §5.4: ranges per set are kept only when the number of sets written is one
    the editor allows and equals their count; a run day without a name is called « Séance »; the increment of a custom
    exercise stays between 0.25 and 20 kg and is not rounded, so one chosen in pounds comes back as it left.
28. The sheet also waits behind the week recap. Each link is a new request: one opened while a sheet is shown replaces
    that sheet, and the same link tapped twice shows a fresh sheet (§7.1).
29. « Ajouter sans l'activer » is confirmed in the sheet by « Programme ajouté. Tu le retrouves dans Séance › Mon
    programme. » and a « Fermer » button. While a save runs, the sheet cannot be closed (§7.3).
30. `make lint` fails when the app's entitlements no longer claim `applinks:pulserecovery.app` (§10).
31. The links the site's tests read from the Swift encoder are in `site/src/lib/shared-program/app-links.json`, written
    by the package tests: the six bundled programs and the program of the tests, « Maison », which the site's test
    compares with a description written by hand (§12).
32. The two buttons of the sheet, and its confirmation, stay docked at the bottom while the program scrolls behind
    them; the sketch of §7.2 has them after the list, three screens down for a six-day program. At accessibility text
    sizes they go back to the end of the content, as the footer of onboarding does: docked, they would hide half of the
    sheet. Three UI tests open a link in the app on the CI simulator (§12).

## 14. Left to the builder

- Type and file names, and how the code is split between `PulseDomain`, `PulseServices` and `TrainFeature`.
- The layout of the sheet and of the page inside the existing design system; the exact wording of the strings, in
  both languages, within the meaning given here.
- How the associated domain file is served (a route handler like `version.txt/route.ts`, or a public file with a
  header rule), and how the two test suites share their fixtures (one source, or two copies with a check).
- How error reports are kept off the two share pages: the script's `data-before-send` hook, or a root layout of
  their own that loads the script without error reporting.
- Whether an end-to-end test of the page is worth adding to `site/e2e`.
- How the sheet confirms « Ajouter sans l'activer ».
