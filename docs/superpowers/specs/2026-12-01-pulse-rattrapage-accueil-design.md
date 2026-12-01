# Rattraper la séance d'hier depuis l'accueil — design

Petit changement. Date : 2026-12-01.

## Pourquoi

Lundi, Push n'a pas été fait. Mardi, Mathéo fait Push sans passer par « Rattraper » dans le Planning. La séance de mardi
valide mardi (toute musculation valide un jour de musculation), lundi reste « manqué » et Pull disparaît sans trace.
Le bouton « Rattraper » existe, mais personne n'y pense le lendemain. L'accueil doit poser la question tout seul.

## Objectif

Le lendemain d'une séance manquée, la carte « Séance du jour » demande : faire la séance d'hier, ou garder celle prévue.

## Non-objectifs

- Décaler toute la semaine d'un jour (option B écartée : Pull saute, la semaine type reprend).
- Rattraper d'une semaine sur l'autre (un dimanche manqué n'est pas proposé le lundi : `CatchUp` reste dans la semaine).
- Proposer un jour manqué plus ancien qu'hier.
- Reconnaître après coup une séance faite avec la routine d'hier.
- Notification.

## Approches

- **A. Rattrapage sur aujourd'hui (retenue).** Réutilise `CatchUp` / `PlanningService.catchUp(_:on:)` avec aujourd'hui pour
  cible : la séance d'hier remplace celle du jour, hier passe « Rattrapée », le reste de la semaine ne bouge pas.
  « Rétablir la semaine type » l'annule déjà.
- **B. Décaler la semaine.** Pull passe au lendemain, et ainsi de suite jusqu'au prochain repos. Rien n'est perdu, mais touche
  plusieurs jours et bute sur les repos imposés. Écartée par Mathéo.

## Comportement

- **Quand la question apparaît** : hier est dans la semaine en cours, `CatchUp.canCatchUp(hier)` est vrai, et
  `CatchUp.targets(for: hier, in: [aujourd'hui])` n'est pas vide (aujourd'hui n'est ni validé, ni repos imposé). Pas de séance
  en cours, pas de carte « séance faite ». Elle vaut pour un jour de musculation, de course, de mobilité (surmenage) ou de
  repos.
- **Où** : en tête de la carte « Séance du jour », une ligne « Hier, Push n'a pas été fait. » et deux boutons :
  « Faire Push » / « Garder Pull » (jour de repos : « Garder le repos »).
- **« Faire Push »** : `PlanningService.catchUp(hier, on: aujourd'hui)`, puis l'accueil se relit et montre Push, avec les
  ajustements du score du jour. Le Planning montre lundi « Rattrapée ». Une erreur s'affiche sur la carte.
- **« Garder Pull »** : la question disparaît pour ce jour manqué, mémorisée sur l'appareil (clé : la date d'hier), pour ne
  pas revenir à chaque actualisation.

## Ce qui change (côté code)

- `TodayEnvironment` reçoit le `PlanningService` (optionnel ; `nil` : pas de question), branché dans
  `AppDependencies+Environments.swift`.
- `TodayModel` calcule l'offre de rattrapage à chaque actualisation (lecture de la semaine via le service de planning) et
  expose les deux actions.
- `SessionCard` affiche la ligne et les deux boutons ; textes localisés FR/EN.
- Tests : conditions d'apparition (hier manqué / fait / rattrapé, semaine précédente, aujourd'hui validé, repos imposé,
  « Garder » mémorisé) et effet de « Faire ».

## Laissé au builder

Le style exact de la ligne (dans le langage Argentique de la carte), le nom des types, la clé de mémorisation.
