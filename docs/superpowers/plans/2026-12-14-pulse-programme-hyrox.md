# Programme « Préparation Hyrox » — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** ajouter un 6ᵉ modèle de programme, `hyrox`, avec 7 exercices de stations, un plan de mouvement `conditioning` et un matériel `medicineBall`.

**Architecture :** tout passe par le contenu embarqué de `PulseContent` (JSON validé par `ContentValidator`). Deux enums de `PulseDomain` gagnent un cas chacun, ce qui oblige à compléter les `switch` exhaustifs qui les lisent. La séance en direct n'est pas touchée : les stations s'appuient sur le chronométrage existant (`tracksDuration`).

**Tech Stack :** Swift 6, Swift Testing, SwiftPM, JSON du bundle, catalogues `.xcstrings`.

**Spec :** `docs/superpowers/specs/2026-12-14-pulse-programme-hyrox-design.md`

## Global Constraints

- Ce poste est sous Windows et n'a pas `swift` : les tests Swift tournent dans la CI GitHub (`make lint` + `make -k test-packages`) sur la PR. En local, on vérifie seulement que le JSON se lit, avec `node -e`.
- Tout texte embarqué est bilingue fr/en. Une nouvelle chaîne `String(localized:)` de `PulseContent` reçoit son entrée `en` « translated » dans `Packages/PulseContent/Sources/PulseContent/Resources/Localizable.xcstrings`.
- Exercice : 3 consignes, 2 ou 3 erreurs, chacune de 90 caractères au plus (fr et en en même nombre), exactement 3 alternatives **du même plan**, incrément 1,25, 2,5 ou 5, repos 60, 90, 120 ou 180.
- Modèle : 1 à 6 séries, RPE de 6 à 10 par pas de 0,5, repos 60, 90, 120 ou 180, super sets de 2 à 5 exercices consécutifs, 1 à 10 exercices par jour.
- Aucun `Co-Authored-By` ni aucune mention de Claude dans les commits et la PR.
- Branche : `programme-hyrox` (déjà créée, la conception y est commitée).

## Review Focus

1. **Recommandation à l'onboarding** : un profil endurance ou équilibré ne doit jamais se voir recommander `hyrox` d'office. Test dans la tâche 3.
2. **Gainages des programmes existants** : après correction, une planche ne doit plus proposer 1 s. Test dans la tâche 1, qui compare les valeurs de chaque gainage.
3. **« Remplacer » sur une station** : les alternatives restent dans `conditioning`, jamais un tirage poulie. Couvert par la règle `alternatives` du validateur, avec en plus un test explicite dans la tâche 2.
4. **Utilisateur « salle à domicile »** : les wall balls (medicine ball) et le farmer's carry (kettlebell) doivent lui rester accessibles. Test sur `allowedEquipment` dans la tâche 2.
5. **Libellés en anglais** : « Conditioning » et « Medicine ball » s'affichent en anglais. Couvert par `scripts/check-localizations.py` dans `make lint`, et par un test du libellé français dans la tâche 2.

---

### Task 1 : les durées d'un modèle se comptent en secondes (10 à 300)

**Files :**
- Modify : `Packages/PulseContent/Sources/PulseContent/TemplateRules.swift` (`exerciseIssues`)
- Modify : `Packages/PulseContent/Tests/PulseContentTests/Support/Fixtures.swift` (`exercise(…)` gagne `tracksDuration: Bool = false`, passé à `Exercise.init`)
- Modify : `Packages/PulseContent/Sources/PulseContent/Resources/Programs/full-body.json`, `upper-lower.json`, `runner-strength.json`
- Test : `Packages/PulseContent/Tests/PulseContentTests/ContentValidatorTests.swift`, `BundledProgramsTests.swift`

**Interfaces :**
- Produces : `TemplateRules.durationSeconds: ClosedRange<Int> = 10...300` (interne au module) ; `Fixtures.exercise(id:…, tracksDuration:)`.

- [ ] **Étape 1 : écrire les tests qui échouent**, dans `ContentValidatorTests.swift` :

```swift
@Test func durationTargetsAreSecondsFromTenToThreeHundred() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0] = Fixtures.exercise(id: "p-1", alternatives: ["p-2", "p-3", "p-4"], tracksDuration: true)
    let accepted = Fixtures.strengthDay(id: "a", exercises: [Fixtures.templateExercise("p-1", repsMin: 45, repsMax: 60)])
    let tooShort = Fixtures.strengthDay(id: "b", exercises: [Fixtures.templateExercise("p-1", repsMin: 5, repsMax: 10)])
    let tooLong = Fixtures.strengthDay(id: "c", exercises: [Fixtures.templateExercise("p-1", repsMin: 60, repsMax: 301)])
    let repsStillCapped = Fixtures.strengthDay(id: "d", exercises: [Fixtures.templateExercise("p-2", repsMin: 45, repsMax: 60)])
    let template = Fixtures.template(days: [accepted, tooShort, tooLong, repsStillCapped],
                                     suggestedWeek: ["a", "b", "c", "d", nil, nil, nil], sessionsPerWeek: 4)
    let issues = ContentValidator.issues(in: Fixtures.library(exercises: exercises, templates: [template]), ignoring: [.exerciseCount])
    #expect(issues.map(\.subject) == ["t/b/p-1", "t/c/p-1", "t/d/p-2"])
    #expect(issues.allSatisfy { $0.rule == .templateReps })
}
```

Dans `BundledProgramsTests.swift` :

```swift
@Test func coreHoldsLastRealisticSeconds() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let holds = lib.programTemplates.flatMap { template in
        template.days.flatMap { day in
            day.exercises.filter { lib.exercise(id: $0.exercise)?.tracksDuration == true }
                .map { "\(template.id)/\($0.exercise) \($0.repsMin)-\($0.repsMax)" }
        }
    }
    #expect(holds.filter { !$0.hasPrefix("hyrox/") } == [
        "upper-lower/plank 30-45", "full-body/plank 30-45",
        "runner-strength/side-plank 20-30", "runner-strength/copenhagen-plank 15-20"
    ])
}
```

- [ ] **Étape 2 : implémenter.** Dans `exerciseIssues`, si `library.exercise(id:)?.tracksDuration == true`, la règle `.templateReps` exige `durationSeconds.contains(repsMin) && repsMin <= repsMax && durationSeconds.contains(repsMax)`, avec le message « durée : 10 ≤ min ≤ max ≤ 300 s ». Sinon, la règle actuelle (1 ≤ min ≤ max ≤ 30) s'applique. Un exercice inconnu suit la règle des reps.
- [ ] **Étape 3 : corriger les gainages** (`repsMin`/`repsMax`) : `plank` 30/45 dans full-body et upper-lower, `side-plank` 20/30 et `copenhagen-plank` 15/20 dans runner-strength.
- [ ] **Étape 4 : vérifier que le JSON se lit.** Lancer `node -e "for (const f of process.argv.slice(1)) JSON.parse(require('fs').readFileSync(f))" Packages/PulseContent/Sources/PulseContent/Resources/Programs/*.json`. Attendu : aucune sortie.
- [ ] **Étape 5 : commit** « Modèles : une durée se compte en secondes, de 10 à 300 ; les gainages ne démarrent plus à 1 s ».

### Task 2 : plan `conditioning`, matériel `medicineBall` et 7 exercices de stations

**Files :**
- Modify : `Packages/PulseDomain/Sources/PulseDomain/Content/ContentEnums.swift`. Ajouter `case medicineBall` à `Equipment` (après `kettlebell`) et `case conditioning` à `MovementPattern` (en dernier).
- Modify : `Packages/PulseContent/Sources/PulseContent/ContentEnums+Localized.swift`. Ajouter `.medicineBall` → « Medicine ball » et `.conditioning` → « Conditionnement ».
- Modify : `Packages/PulseContent/Sources/PulseContent/Resources/Localizable.xcstrings`. « Medicine ball » → en « Medicine ball », « Conditionnement » → en « Conditioning ».
- Modify : `Packages/PulseFeatures/Sources/TrainFeature/Library/ExerciseSymbol.swift`. `.conditioning` → `"figure.highintensity.intervaltraining"`.
- Modify : `Packages/PulseRecoveryEngine/Sources/PulseRecoveryEngine/Progression/EquivalentLoad.swift`. `.medicineBall` rejoint `case .band, .bodyweight: nil`.
- Modify : `Packages/PulseFeatures/Sources/PulseServices/Program/EquipmentAccess+Allowed.swift`. `homeGym` gagne `.medicineBall`.
- Modify : `Packages/PulseContent/Sources/PulseContent/ContentValidator.swift`. `expectedExerciseCount = 100`.
- Modify : `Packages/PulseContent/Sources/PulseContent/Resources/exercises.json`. `contentVersion` passe à `"1.3.0"` et les 7 exercices sont ajoutés en fin de liste.
- Test : `Packages/PulseContent/Tests/PulseContentTests/BundledExercisesTests.swift`, `LocalizedNamesTests.swift` ; `Packages/PulseFeatures/Tests/PulseServicesTests/` (test d'`allowedEquipment` à côté des tests existants d'`EquipmentAccess`, sinon dans un nouveau `EquipmentAccessTests.swift`).

**Interfaces :**
- Produces : `Equipment.medicineBall`, `MovementPattern.conditioning`, et les ids d'exercices utilisés par la tâche 3.

Les exercices, à reprendre tels quels. Les consignes et les erreurs sont rédigées par l'implémenteur, dans le ton des fiches existantes. `riskAreas` reste vide partout, car `riskAreasMatchTheSpecTable` fige la table.

| id | fr / en | primary | secondary | equipment | region | compound | loadKind | incr. | rest | tracksDuration | alternatives |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `ski-erg` | SkiErg / SkiErg | lats, triceps | abs, glutes, upperBack | machine | upper | oui | external | 2.5 | 90 | oui | rowing-machine, sled-pull, burpee-broad-jump |
| `rowing-machine` | Rameur / Rowing Machine | upperBack, lats | quads, glutes, biceps, abs | machine | upper | oui | external | 2.5 | 90 | oui | ski-erg, sled-pull, farmers-carry |
| `sled-push` | Poussée de traîneau / Sled Push | quads, glutes | calves, hamstrings, triceps, abs | machine | lower | oui | external | 5 | 120 | oui | sled-pull, wall-ball, burpee-broad-jump |
| `sled-pull` | Tirage de traîneau / Sled Pull | hamstrings, glutes, upperBack | lats, biceps, forearms, calves | machine | lower | oui | external | 5 | 120 | oui | sled-push, rowing-machine, farmers-carry |
| `farmers-carry` | Farmer's carry / Farmer's Carry | forearms, traps | abs, obliques, glutes | kettlebell | upper | oui | external | 2.5 | 90 | oui | sled-pull, sled-push, rowing-machine |
| `burpee-broad-jump` | Burpee saut en longueur / Burpee Broad Jump | quads, glutes | chest, triceps, abs, calves | bodyweight | lower | oui | bodyweight | 2.5 | 90 | non | wall-ball, sled-push, ski-erg |
| `wall-ball` | Wall ball / Wall Ball | quads, glutes, frontDelts | triceps, abs, calves | medicineBall | lower | oui | external | 1.25 | 90 | non | burpee-broad-jump, sled-push, ski-erg |

Tous les exercices ont `isUnilateral: false`.

- [ ] **Étape 1 : écrire les tests qui échouent.**
  - Dans `BundledExercisesTests.swift`, mettre à jour `bundledCatalogIsCompleteAndValid` et `catalogHas93ValidExercises` (renommé `catalogHas100ValidExercises`) : 100 exercices, `contentVersion == "1.3.0"`, `lib.exercises.filter(\.tracksDuration).count == 8`, et `MovementPattern.allCases` couvre `conditioning` avec au moins 4 exercices.
  - Ajouter :

```swift
@Test func hyroxStationsReplaceOnlyByStations() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let stations = ["ski-erg", "rowing-machine", "sled-push", "sled-pull", "farmers-carry", "burpee-broad-jump", "wall-ball"]
    #expect(lib.exercises.filter { $0.pattern == .conditioning }.map(\.id) == stations)
    for id in stations {
        let exercise = try #require(lib.exercise(id: id))
        #expect(exercise.alternatives.allSatisfy { lib.exercise(id: $0)?.pattern == .conditioning }, Comment(rawValue: id))
    }
    #expect(lib.exercise(id: "wall-ball")?.equipment == .medicineBall)
    #expect(lib.exercise(id: "ski-erg")?.tracksDuration == true && lib.exercise(id: "wall-ball")?.tracksDuration == false)
}
```

  - Dans `LocalizedNamesTests.swift` : `#expect(MovementPattern.conditioning.localizedName == "Conditionnement")` et `#expect(Equipment.medicineBall.localizedName == "Medicine ball")`.
  - Côté PulseServices : `#expect(EquipmentAccess.homeGym.allowedEquipment.contains(.medicineBall))` et `#expect(!EquipmentAccess.bodyweight.allowedEquipment.contains(.medicineBall))`.
- [ ] **Étape 2 : implémenter** les enums, les `switch` et les 7 entrées JSON listés plus haut. Vérifier par `grep -rn "case .coreStability\|case .kettlebell" --include=*.swift Packages Pulse PulseWidgets` (seuls `ContentEnums+Localized.swift`, `ExerciseSymbol.swift` et `EquivalentLoad.swift` doivent sortir) qu'aucun autre `switch` exhaustif n'a été oublié : le compilateur ne tournera qu'en CI.
- [ ] **Étape 3 : vérifier en local** que `exercises.json` se lit (avec `node -e … JSON.parse`), puis compter les exercices : `node -e "console.log(require('./Packages/PulseContent/Sources/PulseContent/Resources/exercises.json').exercises.length)"`. Attendu : `100`.
- [ ] **Étape 4 : commit** « Bibliothèque : 7 stations Hyrox, plan Conditionnement et medicine ball ».

### Task 3 : le modèle `hyrox`

**Files :**
- Create : `Packages/PulseContent/Sources/PulseContent/Resources/Programs/hyrox.json`
- Modify : `Packages/PulseContent/Sources/PulseContent/Resources/programs.json`. Ajouter `"hyrox"` **après** `"runner-strength"`.
- Test : `Packages/PulseContent/Tests/PulseContentTests/BundledProgramsTests.swift`, `Packages/PulseFeatures/Tests/PulseServicesTests/TemplateRecommenderTests.swift`

**Interfaces :**
- Consumes : les ids de la tâche 2, `walking-lunge-dumbbell`, `back-squat-barbell`, `romanian-deadlift-barbell`, `barbell-row` et `overhead-press-barbell`.

Le modèle :
- **Nom** : « Préparation Hyrox » / « Hyrox Prep ».
- **Résumé** : « Course, force fonctionnelle et circuit des stations Hyrox, sur cinq séances par semaine. » / « Running, functional strength and a Hyrox station circuit, over five sessions a week. »
- **Autres champs** : `recommendedFor` `{ "focus": "endurance", "daysPerWeek": [5] }`, `sessionsPerWeek: 5`.
- **Semaine type** : `["functional-strength", "easy-run", "stations", null, "intervals", "long-run", null]`. C'est voulu : les deux jours lourds pour les jambes (lundi et mercredi) ne précèdent jamais un fractionné ni une sortie longue, ce qui respecte la règle anti-interférence.

Les jours :
- `easy-run` : « Course facile » / « Easy run », course `easy`, 40 min.
- `intervals` : « Fractionné » / « Intervals », course `intervals`, 35 min. Un jour de modèle ne porte pas de séance de fractionné guidée : il se lance comme un fractionné libre de 35 min.
- `long-run` : « Sortie longue » / « Long run », course `long`, 60 min.
- `functional-strength` et `stations` : les tableaux de l'étape 1, RPE 8 partout.

- [ ] **Étape 1 : écrire les tests qui échouent.**
  - Dans `BundledProgramsTests.swift`, renommer `fiveTemplatesInOrderAndValid` en `sixTemplatesInOrderAndValid` et attendre `[…, "runner-strength", "hyrox"]`.
  - Ajouter :

```swift
@Test func hyroxMatchesItsFrame() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    let hyrox = try #require(lib.programTemplate(id: "hyrox"))
    #expect(hyrox.recommendedFor == TemplateRecommendation(focus: .endurance, daysPerWeek: [5]) && hyrox.sessionsPerWeek == 5)
    #expect(hyrox.suggestedWeek == ["functional-strength", "easy-run", "stations", nil, "intervals", "long-run", nil])
    #expect(hyrox.days.filter { $0.kind == .run }.map { $0.run } == [
        RunTarget(type: .easy, targetMinutes: 40), RunTarget(type: .intervals, targetMinutes: 35), RunTarget(type: .long, targetMinutes: 60)
    ])
    let rows: [Row] = [
        Row("functional-strength", "back-squat-barbell", 4, 5, 8, 8, 180),
        Row("functional-strength", "romanian-deadlift-barbell", 3, 6, 10, 8, 120),
        Row("functional-strength", "walking-lunge-dumbbell", 3, 10, 12, 8, 90),
        Row("functional-strength", "barbell-row", 3, 8, 10, 8, 90),
        Row("functional-strength", "overhead-press-barbell", 3, 6, 10, 8, 90),
        Row("functional-strength", "farmers-carry", 3, 40, 60, 8, 90),
        Row("stations", "ski-erg", 4, 60, 60, 8, 60, 1), Row("stations", "wall-ball", 4, 15, 20, 8, 60, 1),
        Row("stations", "sled-push", 4, 20, 30, 8, 120, 1),
        Row("stations", "rowing-machine", 3, 60, 60, 8, 60, 2), Row("stations", "burpee-broad-jump", 3, 8, 10, 8, 60, 2),
        Row("stations", "walking-lunge-dumbbell", 3, 10, 12, 8, 60, 2), Row("stations", "farmers-carry", 3, 30, 45, 8, 120, 2)
    ]
    let flat = hyrox.days.flatMap { day in
        day.exercises.map { Row(day.id, $0.exercise, $0.sets, $0.repsMin, $0.repsMax, $0.targetRPE, $0.restSeconds, $0.supersetGroup) }
    }
    #expect(flat == rows)
}
```

  - Dans `TemplateRecommenderTests.swift` : `templatesCountTheirStrengthDays` attend aussi `"hyrox": 2` ; `onlyBalancedTemplatesCanBeShortened` reste inchangé et doit passer. Ajouter :

```swift
@Test func hyroxIsNeverRecommendedOutright() {
    for focus in stride(from: 0.0, through: 1.0, by: 0.05) {
        for days in 2...7 {
            #expect(TemplateRecommender.recommendedID(focus: focus, daysPerWeek: days, templates: templates) != "hyrox",
                    "focus \(focus), \(days) séances")
        }
    }
}
```

- [ ] **Étape 2 : écrire `hyrox.json`** sur le modèle de `runner-strength.json`, avec les valeurs du test, puis ajouter l'id à `programs.json`.
- [ ] **Étape 3 : vérifier en local** que les deux fichiers se lisent (`node -e … JSON.parse`).
- [ ] **Étape 4 : commit** « Programmes : Préparation Hyrox ».

### Task 4 : PR et CI

- [ ] **Étape 1 : pousser** `programme-hyrox` et ouvrir la PR vers `master`. Titre : « Programme Préparation Hyrox ». Le corps résume le changement, renvoie à la spec et mentionne #307 pour la suite. Aucune attribution Claude.
- [ ] **Étape 2 : suivre la CI.** Les jobs « Lint et tests des packages » et « Compilation Release de l'app » doivent passer. Un échec se corrige sur la branche, en repartant de son log.
