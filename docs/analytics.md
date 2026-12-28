# Anonymous usage statistics

Pulse counts which screens are opened and which features are used, to know what to improve. Nothing else.

- **Where**: the publisher's self-hosted [Umami](https://umami.is) at `https://stats.seonay.eu`, in France, website "Pulse iOS"
  (`e0462c88-9159-46a3-b027-f7e0bc7281d8`), hostname `app.pulserecovery.app`. No third party, no SDK: one `POST /api/send`
  per event with `URLSession` (`UmamiAnalytics`, in `PulseServices`).
- **What is never sent**: no user, device, install or advertising identifier (no IDFA, no IDFV, no `distinct_id`), no value
  read from Apple Health or computed from it (no score, no category, no weight, no heart rate), no free text (no name, title,
  note), no exact count. Counts are sent as buckets (`AnalyticsBucket`).
- **What Umami derives on its side**: the browser, OS and device type from the user agent
  (`Mozilla/5.0 (iPhone; CPU iPhone OS 26_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Pulse/1.0.7`:
  model family and iOS version only), the screen size in points, the app language and region (`fr-FR`), and the country,
  region and city from the IP address. Umami does not store the IP address. Its session id is a hash of the website, the IP
  address, the user agent and a salt that rotates every month: it cannot follow a person from one month to the next, and
  nothing on the iPhone identifies it.
- **Retention**: 25 months, then automatic deletion on the server.
- **Opt-out**: Profile › Settings › About › "Partager des statistiques d'usage anonymes" ("Share anonymous usage
  statistics"), on by default. Turned off, not a single event leaves the iPhone from the next one on. The choice is kept per
  device, in its own preferences suite (`<bundle id>.analytics`): "Delete everything" does not turn statistics back on.
- **When nothing is sent at all**: Debug builds, and with them unit tests, UI tests and SwiftUI previews (`NoAnalytics`); the
  widget extension has no tracker. Only Release builds (TestFlight and App Store) send.
- **Offline**: an event that cannot be sent is dropped (10 s timeout, no retry, no queue).

Every event is built by a factory of
[`AnalyticsEvent+Catalog.swift`](../Packages/PulseFeatures/Sources/PulseServices/Analytics/AnalyticsEvent+Catalog.swift).
A name, once shipped, never changes meaning: add a new one instead. Keep this page, the privacy policy
(`docs/confidentialite/`) and the App Store privacy answers (`docs/app-store/fiche.md`, §1) true for the build sent.

## Screen views

A screen view is an Umami page view: `url` is the path below, `title` the English title, no `name`. An event without a path
is filed under the last screen viewed.

| Path | When |
| :--- | :--- |
| `/today` | The Today tab is selected (also at launch). |
| `/today/why` | "Why" opens from the score card or Siri. |
| `/planning` | The Planning tab is selected. |
| `/session` | The Session tab is selected. |
| `/session/live` | The live session screen is presented. |
| `/stats` | The Stats tab is selected. |
| `/profile` | The Profile tab is selected. |
| `/profile/settings` | Settings appears. |
| `/profile/settings/<page>` | A Settings page appears: `profile`, `health`, `adaptation`, `session`, `equipment`, `run`, `sleep`, `notifications`, `display`, `about`. |
| `/run` | The run screen is presented. |
| `/mixed` | The mixed day screen (Hyrox: runs and stations on one stopwatch) is presented: start, running or recap. |
| `/week-review` | The weekly review sheet opens. |
| `/onboarding/<step>` | An onboarding step is shown: `welcome`, `health`, `profile`, `goals`, `constraints`, `program`, `calibration`. |

## Events

| Name | Properties | When |
| :--- | :--- | :--- |
| `app-open` | `version` ("1.0.7"), `build` ("27") | The app comes to the foreground, launch included. |
| `widget-installed` | `kind` (widget kind), `family` (`systemSmall`, `accessoryCircular`… or `control`) | A widget or control is seen for the first time on this device, at app open. |
| `onboarding-started` | — | "Get started" on the welcome screen. |
| `onboarding-step` | `step` (`health` … `calibration`) | A step is reached going forward. |
| `onboarding-completed` | `program` (`template` or `custom`), `morning_notification` (bool) | The onboarding ends. |
| `onboarding-restored` | — | A finished profile arrived from iCloud: the onboarding is skipped. |
| `health-permission` | `result` (`requested`, `failed`, `skipped`), `source` (`onboarding`, `after-onboarding`) | Apple Health access was asked, failed or skipped. HealthKit never tells whether reading was granted: `requested` only means the system sheet was answered. |
| `notification-permission` | `granted` (bool) | iOS answered the notification prompt; sent only when iOS actually showed it. |
| `recovery-score-viewed` | — | The day's score is shown on Today, once a day per launch. The score is never sent. |
| `check-in-completed` | — | The morning check-in is saved from Today. |
| `workout-started` | `mode` (`live` or `past`), `type` (`program` or `free`) | A strength session starts (or a past session entry). |
| `workout-completed` | `mode`, `exercises` (`0`, `1-3`, `4-6`, `7-9`, `10+`), `sets` (`0`, `1-9`, `10-19`, `20-29`, `30+`) | A strength session is saved. |
| `workout-abandoned` | `mode` | A strength session is abandoned. |
| `run-started` | `type` (`easy`, `intervals`, `long`, `free`) | A run starts. |
| `run-completed` | — | A run is saved (finished or saved after an interruption). |
| `activity-logged` | `type` (`pilates`, `golf`, `swimming`… or `other`; never the name typed for "Other activity") | An activity is logged by hand from the Train tab. |
| `mixed-session-started` | `steps` (`0`, `1-9`, `10-19`, `20-29`, `30+`) | A mixed day (Hyrox: runs and stations on one stopwatch) starts. |
| `mixed-session-finished` | `result` (`completed` when every step was done, `stopped` otherwise), `steps` done (`0`, `1-9`, `10-19`, `20-29`, `30+`) | A mixed day is saved, at its last step, with « Arrêter » or after an interruption. Nothing is sent when it is discarded. |
| `hevy-import-completed` | `sessions` (`0`, `1`, `2-9`, `10-49`, `50+`) | A Hevy import ends. |
| `program-shared` | — | "Partager le programme" ("Share program") is tapped in the program editor. Nothing of the program is sent: no name, no count. |
| `program-link-opened` | `result` (`ok`, `invalid`, `newer`) | The app reads the link of a shared program: read, incomplete or damaged, or written by a later version of Pulse. The link itself is never sent. |
| `program-imported` | `activated` (bool) | A program received by link is saved, as the active program or not. |

Pulse has no paywall, subscription or in-app purchase: there is no purchase funnel to report.

## Checking an event by hand

The payload the app sends (`UmamiAnalytics.request`), for a test from a terminal:

```sh
curl -sS -o /dev/null -w '%{http_code}\n' https://stats.seonay.eu/api/send \
  -H 'Content-Type: application/json' \
  -A 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Pulse/1.0.7' \
  -d '{"type":"event","payload":{"website":"e0462c88-9159-46a3-b027-f7e0bc7281d8","hostname":"app.pulserecovery.app","url":"/today","title":"Today","language":"fr-FR","screen":"393x852","referrer":"","name":"analytics-selftest"}}'
```

Delete such a test event afterwards from Umami's database (`website_event`, `event_data` and the orphan `session`).
