# Rattraper la séance d'hier depuis l'accueil — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Le lendemain d'une séance manquée, la carte « Séance du jour » propose « Faire <séance d'hier> » ou « Garder <séance du jour> ».

**Architecture:** `PlanningService` calcule l'offre (hier manqué, rattrapable sur aujourd'hui, même semaine) en réutilisant
`WeekSchedule` et `CatchUp`. `TodayModel` la lit à chaque actualisation, « Faire » appelle `PlanningService.catchUp(_:on:)`,
« Garder » mémorise le jour manqué dans une petite préférence `UserDefaults`. `SessionCard` affiche la question en tête.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, SPM (`Packages/PulseFeatures`), String Catalogs.

**Spec:** `docs/superpowers/specs/2026-12-01-pulse-rattrapage-accueil-design.md`

## Global Constraints

- Ne jamais lancer le simulateur : pas de `xcodebuild test`, `make test`, `make test-app`. Vérifier avec `swift test --package-path Packages/PulseFeatures`, `make lint`, `make build-release`.
- Branche `rattrapage-accueil` depuis `master`. Vérifier `git branch --show-current` avant chaque commit ; `git push origin rattrapage-accueil`.
- Avant chaque commit : `git status --short`, ajouter les nouveaux fichiers par nom, laisser `.agents/` et `.gemini/` hors du commit. Lint puis commit en deux étapes séparées.
- Aucun trailer `Co-Authored-By` dans les commits.
- Commentaires et textes en français ; chaque nouveau texte affiché a sa traduction anglaise dans le `Localizable.xcstrings` du module.
- Seulement la veille, seulement dans la semaine en cours (lundi → dimanche, `WeekSchedule.weekStart`).

## Review Focus

- Séance en cours aujourd'hui (pas encore terminée) : la question ne s'affiche pas (carte « Reprendre »). → test Task 2 `noPromptWhileASessionIsInProgress`.
- Après « Faire Pull », l'actualisation suivante ne repose pas la question (hier est « Rattrapée »). → test Task 1 `noOfferOnceCaughtUp`, Task 2 `acceptingSwapsTodaysCard`.
- « Garder » survit à une nouvelle actualisation et à un nouveau modèle (relance de l'app). → test Task 2 `keepingHidesThePromptForGood`.
- Lundi après un dimanche manqué : pas de question (semaine précédente). → test Task 1 `noOfferAcrossWeeks`.
- Jour de repos imposé aujourd'hui : pas de question. → test Task 1 `noOfferOnAMandatoryRestDay`.

---

### Task 1: L'offre de rattrapage dans `PlanningService`

**Files:**
- Modify: `Packages/PulseFeatures/Sources/PulseServices/Planning/CatchUp.swift` (ajouter `CatchUpOffer`)
- Modify: `Packages/PulseFeatures/Sources/PulseServices/Planning/PlanningService+CatchUp.swift` (ajouter `catchUpOffer()`)
- Create: `Packages/PulseFeatures/Sources/PulseServices/Planning/CatchUpDismissals.swift`
- Test: `Packages/PulseFeatures/Tests/PulseServicesTests/PlanningServiceCatchUpOfferTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public struct CatchUpOffer: Sendable, Equatable {
      public var missedDate: Date      // hier, à minuit
      public var missed: RoutineDay    // la séance manquée
      public var today: Date           // aujourd'hui, à minuit
      public var replaces: RoutineDay? // la séance du jour ; nil un jour de repos
  }
  extension PlanningService { public func catchUpOffer() async throws -> CatchUpOffer? }
  public protocol CatchUpDismissals: Sendable {
      func isDismissed(_ missedDate: Date) -> Bool
      func dismiss(_ missedDate: Date)
  }
  public final class UserDefaultsCatchUpDismissals: CatchUpDismissals { public init(suiteName: String?) }
  public final class InMemoryCatchUpDismissals: CatchUpDismissals { public init() }
  ```

- [ ] **Step 1: Write the failing tests** — même montage que `PlanningServiceCatchUpTests` (`PlanningFixtures`, semaine Push/Pull/Legs/Endurance/Push/–/–, profil `restWeekdays: [.sunday]`, `MutableClock`). Tests :
  - `offerOnTheDayAfterAMissedSession` : horloge `2026-11-18T12:00` → `offer.missed.name == "Pull"`, `offer.missedDate == day("2026-11-17")`, `offer.today == day("2026-11-18")`, `offer.replaces?.name == "Legs"`.
  - `noOfferWhenYesterdayWasDone` : séance `2026-11-17T18:00` → `nil`.
  - `noOfferWhenTodayIsDone` : séance `2026-11-18T08:00` → `nil`.
  - `noOfferOnceCaughtUp` : `catchUp(day("2026-11-17"), on: day("2026-11-18"))` → `catchUpOffer() == nil` et `overview().days[2].routine?.name == "Pull"`.
  - `offerOnARestDay` : horloge `2026-11-21T10:00` (samedi), vendredi Push manqué → `missed.name == "Push"`, `replaces == nil`.
  - `noOfferOnAMandatoryRestDay` : `Fixture.moved(Fixture.push, on: "2026-11-21", from: nil)` enregistré, horloge `2026-11-22T10:00` → `nil`.
  - `noOfferAcrossWeeks` : profil sans repos imposé, `Fixture.moved(Fixture.push, on: "2026-11-22", from: nil)`, horloge `2026-11-23T10:00` → `nil`.
  - `noOfferWithoutProgram` : aucun programme → `nil`.
  - `userDefaultsDismissalsRemember` : suite `"test.catchUp.\(UUID())"`, `dismiss(d)` → une nouvelle instance sur la même suite dit `isDismissed(d) == true`, `isDismissed(autreJour) == false` ; supprimer la suite à la fin.

- [ ] **Step 2: Run to verify they fail**
  Run: `swift test --package-path Packages/PulseFeatures --filter PlanningServiceCatchUpOfferTests`
  Expected: échec de compilation (`catchUpOffer` inconnu).

- [ ] **Step 3: Implement**
  - `catchUpOffer()` : lit profil + programme (`profileAndProgram()`), sans programme → `nil`. `today = startOfDay(now)`, `yesterday = today − 1 jour` ; si `yesterday < weekStart` → `nil`. Lit les lignes et les séances de la semaine (comme `catchUpInQueue`), construit les deux `PlanningDay` avec `WeekSchedule.day(on:context:today:)`, renvoie l'offre si `CatchUp.targets(for: yesterdayDay, in: [todayDay]).first` existe (`replaces` = sa `replaces`, `missed` = `yesterdayDay.routine!` garanti par `canCatchUp`). Lecture seule, hors de la file `writes`.
  - `UserDefaultsCatchUpDismissals` : une seule clé `"pulse.catchUp.dismissedMissedDay"` qui garde le `timeIntervalSince1970` du dernier jour refusé (hier change chaque jour, un seul suffit). Même motif que `UserDefaultsOnceLog` (ne retient que le nom de la suite). `InMemoryCatchUpDismissals` avec `Mutex<Date?>`.

- [ ] **Step 4: Run to verify they pass** — même commande, Expected: tous verts ; puis `swift test --package-path Packages/PulseFeatures --filter CatchUp` reste vert.

- [ ] **Step 5: Commit** — `git add` des 4 fichiers par nom ; message : « Rattrapage : PlanningService propose la séance manquée hier ».

---

### Task 2: La question sur la carte de l'accueil

**Files:**
- Modify: `Packages/PulseFeatures/Sources/TodayFeature/TodayEnvironment.swift` (ajouter `planning: PlanningService?` et `catchUpDismissals: any CatchUpDismissals`, défauts `nil` / `InMemoryCatchUpDismissals()`)
- Create: `Packages/PulseFeatures/Sources/TodayFeature/TodayModel+CatchUp.swift`
- Modify: `Packages/PulseFeatures/Sources/TodayFeature/TodayModel.swift` (stockage + lecture dans `refresh()`)
- Create: `Packages/PulseFeatures/Sources/TodayFeature/Views/CatchUpPrompt.swift`
- Modify: `Packages/PulseFeatures/Sources/TodayFeature/Views/SessionCard.swift` (la question en tête du `VStack`)
- Modify: `Packages/PulseFeatures/Sources/TodayFeature/TodayIdentifiers.swift` (`catchUpAccept`, `catchUpKeep`)
- Modify: `Packages/PulseFeatures/Sources/TodayFeature/Resources/Localizable.xcstrings`
- Modify: `Packages/PulseFeatures/Tests/TodayFeatureTests/Support/TodayFixture.swift` (`InMemoryScheduledDayRepository`, `PlanningService` passé au `DayRefresher` — `scheduledDays:` et `planning:` — et à l'environnement ; `dismissals` partagé exposé)
- Modify: `Pulse/AppDependencies.swift` (`let catchUpDismissals: any CatchUpDismissals` après `once`, construit avec `UserDefaultsCatchUpDismissals(suiteName: wiring.defaultsSuite)`)
- Modify: `Pulse/AppDependencies+Environments.swift` (`todayEnvironment()` passe `planning: planning, catchUpDismissals: catchUpDismissals`)
- Test: `Packages/PulseFeatures/Tests/TodayFeatureTests/TodayModelCatchUpTests.swift`

**Interfaces:**
- Consumes: `CatchUpOffer`, `PlanningService.catchUpOffer()`, `PlanningService.catchUp(_:on:)`, `CatchUpDismissals` (Task 1).
- Produces (dans `TodayModel`) :
  ```swift
  struct CatchUpPromptContent: Equatable { var message: String; var acceptButton: String; var keepButton: String }
  var catchUpPrompt: CatchUpPromptContent? { get }   // nil hors offre, offre refusée, carte .loading/.noProgram/.done/.inProgress
  var catchUpError: String? { get }
  func acceptCatchUp() async
  func keepPlannedSession()
  ```

- [ ] **Step 1: Write the failing tests** — `TodayFixture` démarre lundi 2 novembre 2026 (PPL 3 : Push lundi, Pull mardi selon `ppl-3`). Placer l'horloge au lendemain d'un jour de séance du template et ne rien enregistrer ce jour-là. Tests :
  - `promptsOnTheDayAfterAMissedSession` : `catchUpPrompt?.message == "Séance d'hier manquée : Push."`, `acceptButton == "Faire Push"`, `keepButton == "Garder <séance du jour du template>"`.
  - `restDayKeepsTheRest` : lendemain d'une séance manquée qui tombe un jour de repos du template → `keepButton == "Garder le repos"`.
  - `acceptingSwapsTodaysCard` : `await acceptCatchUp()` → `catchUpPrompt == nil`, la carte `.strength` a pour titre `Push` (via le `DayRefresher` qui lit les lignes), un nouveau `refresh()` ne repose pas la question.
  - `keepingHidesThePromptForGood` : `keepPlannedSession()` → `nil` ; `refresh()` → toujours `nil` ; un second `fixture.makeModel()` après `refresh()` → `nil` ; la carte garde la séance du jour.
  - `noPromptWhileASessionIsInProgress` : démarrer une séance via `fixture.liveSession` (comme les tests existants de séance en cours) → `catchUpPrompt == nil`.
  - `noPromptWithoutPlanning` : environnement avec `planning: nil` → `nil`.

- [ ] **Step 2: Run to verify they fail**
  Run: `swift test --package-path Packages/PulseFeatures --filter TodayModelCatchUpTests`
  Expected: échec de compilation.

- [ ] **Step 3: Implement**
  - `refresh()` lit l'offre après `showScoreAndSession` : `try? await environment.planning?.catchUpOffer()`, écartée si `environment.catchUpDismissals.isDismissed(offer.missedDate)`. Un échec de lecture = pas de question.
  - Textes exacts (FR → EN) :
    - `"Séance d'hier manquée : \(missed)."` → `"Missed yesterday: \(missed)."`
    - `"Faire \(missed)"` → `"Do \(missed)"`
    - `"Garder \(today)"` → `"Keep \(today)"`
    - `"Garder le repos"` → `"Keep the rest day"`
    - `"Pulse n'a pas pu rattraper la séance d'hier."` → `"Pulse couldn't catch up yesterday's session."`
    - Indice VoiceOver du bouton « Faire » : `"Remplace la séance du jour ; celle d'hier passe rattrapée dans le Planning"` → `"Replaces today's session; yesterday's is marked caught up in Planning"`
  - Les noms viennent de `RoutineDay.name` (ou `runType?.localizedName ?? name` pour une course, comme `SessionCardState`).
  - `acceptCatchUp()` : `try await planning.catchUp(offer.missedDate, on: offer.today)`, efface l'offre puis `await refresh()` ; en cas d'erreur, `catchUpError` et l'offre reste.
  - `keepPlannedSession()` : `dismiss(offer.missedDate)` puis offre à `nil`.
  - `CatchUpPrompt` : ligne `.pulseEyebrow()`-like de l'Argentique au-dessus du contenu de la carte, deux boutons côte à côte (`SecondaryButtonStyle` pour les deux, comme « Démarrer sans check-in »), l'erreur dessous ; identifiants `TodayIdentifiers.catchUpAccept` / `catchUpKeep`. Puis une séparation légère avant le contenu habituel de la carte.

- [ ] **Step 4: Run to verify they pass** — même commande puis `swift test --package-path Packages/PulseFeatures --filter TodayFeatureTests`. Expected: verts.

- [ ] **Step 5: Lint et build** — `make lint` (0 erreur), puis `xcodebuild build -scheme Pulse -destination 'generic/platform=iOS Simulator' -quiet` (compile l'app sans lancer de simulateur ; vérifie le câblage `AppDependencies`).

- [ ] **Step 6: Commit** — `git status --short`, ajouter les nouveaux fichiers par nom ; message : « Accueil : le lendemain d'une séance manquée, faire celle d'hier ou garder celle du jour ».

---

### Task 3: Vérification finale et livraison

- [ ] **Step 1:** `swift test --package-path Packages/PulseFeatures` complet → vert.
- [ ] **Step 2:** `make lint` puis `make build-release` → succès.
- [ ] **Step 3:** Commit du spec et du plan (`docs/superpowers/specs/2026-12-01-pulse-rattrapage-accueil-design.md`, `docs/superpowers/plans/2026-12-01-pulse-rattrapage-accueil.md`).
- [ ] **Step 4:** `git branch --show-current` = `rattrapage-accueil`, `git push origin rattrapage-accueil`, PR vers `master` (ne pas merger).
- [ ] **Step 5:** Archive Release + upload TestFlight selon la mémoire `testflight-upload` (sandbox désactivé).
