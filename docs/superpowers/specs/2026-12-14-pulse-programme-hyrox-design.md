# Programme « Préparation Hyrox » — conception courte

Date : 14 déc. 2026 · Taille : petite mise à jour de contenu, avec trois retouches de code ciblées.

## Intention

Proposer dans Pulse un programme pour les **utilisateurs qui préparent une Hyrox** (pas pour Mathéo, qui ne pratique pas). L'Hyrox enchaîne 8 × (1 km de course + 1 station) : SkiErg 1000 m, poussée et tirage de traîneau 50 m, burpees broad jumps 80 m, rameur 1000 m, farmer's carry 200 m, fentes sac de sable 100 m, 100 wall balls. Le but est d'attirer ce public sur l'App Store avec un programme crédible, livré vite et sans risque pour la review.

## Objectifs / non-objectifs

- **Objectifs** : un 6ᵉ modèle de programme (5 séances/semaine) qui couvre la course, la force fonctionnelle et les stations. Il apparaît dans la liste des programmes (voir §5 pour la recommandation).
- **Non-objectifs (ticket séparé, approche B)** : saisir les stations en **mètres** et créer des **jours mixtes course + stations** (course « compromise »). Cette version n'en fait rien.
- **Anti-objectifs** : un programme qu'un pratiquant jugerait faux, avec par exemple des stations remplacées par du curl ; casser les programmes déjà adoptés ; toucher à la séance en direct.

## Approches

- **A. Contenu seul** : exercices comptés en reps ou en secondes, jours de course et circuits en super set. C'est rapide, mais approximatif sur les stations mesurées en mètres.
- **B. Distances et jours mixtes** : fidèle à la course, mais c'est un gros chantier (séance en direct, progression, records, Santé, widgets).
- **C. A maintenant, B plus tard** : **retenue par Mathéo**. On livre vite et on ne lance B que si le public répond.

## Ce qui change

Point de départ : Pulse sait déjà chronométrer une série (`tracksDuration`, utilisé pour le gainage). Les stations s'appuieront donc sur des **durées**, pas sur des reps truquées.

1. **7 nouveaux exercices** dans `exercises.json` (`contentVersion` 1.2.0 → 1.3.0), en français et en anglais, avec 3 consignes, 2 ou 3 erreurs et 3 alternatives :

   | id | matériel | saisie |
   |---|---|---|
   | `ski-erg` | machine | durée |
   | `rowing-machine` | machine | durée |
   | `sled-push` | machine | durée + charge |
   | `sled-pull` | machine | durée + charge |
   | `farmers-carry` | kettlebell | durée + charge |
   | `burpee-broad-jump` | poids du corps | reps |
   | `wall-ball` | **medicineBall** (nouveau) | reps + charge |

   Les fentes sac de sable réutilisent `walking-lunge-dumbbell` : c'est l'équivalent standard en salle.

2. **Nouveau plan de mouvement `conditioning`** (« Conditionnement »), qui regroupe les 7 exercices. Les alternatives doivent partager le plan : un SkiErg se remplace donc par un rameur ou un traîneau, jamais par un tirage poulie. Il faut un libellé localisé et une icône SF Symbol dans `ExerciseSymbol`.

3. **Nouveau matériel `medicineBall`**, inclus dans « salle complète » et « salle à domicile », avec un libellé localisé.

4. **Règle de validation des durées** (`TemplateRules`) : pour un exercice chronométré, `repsMin`/`repsMax` sont des secondes, autorisées de **10 à 300**. Les exercices en reps gardent 1 à 30. *Découverte au passage* : les gainages des programmes existants (`plank`, `side-plank`, `copenhagen-plank` dans full-body, upper-lower et runner-strength) sont réglés à **1 seconde**. Ils passent à des valeurs réalistes (30 à 45 s environ). Les programmes déjà adoptés ne changent pas, puisque l'adoption les copie.

5. **Le programme `hyrox.json`**, ajouté à `programs.json` **après** `runner-strength`, `recommendedFor` **endurance**, 5 jours. *Correction du constructeur, faite en écrivant le plan* : le recommandeur de l'onboarding choisit d'abord le modèle qui correspond au focus, puis celui dont le nombre de jours de muscu est le plus proche. En « équilibré », le modèle Hyrox (2 jours de muscu) aurait remplacé Full Body chez tout utilisateur qui demande 2 séances de muscu. En « endurance » et rangé après `runner-strength`, il est à égalité avec lui, et c'est donc toujours `runner-strength` qui gagne. Le modèle Hyrox reste visible dans la liste des programmes sans jamais être recommandé d'office, et il ne se raccourcit pas (`canBeShortened` est faux), si bien que le jour des stations n'est jamais retiré.
   - **Course facile** : 40 min.
   - **Force fonctionnelle** : back squat, soulevé de terre roumain, fentes marchées, rowing barre, développé militaire, farmer's carry.
   - **Fractionné** : 35 min de course `intervals`. Un jour de modèle ne porte pas de séance de fractionné guidée : il se lance comme un fractionné libre.
   - **Circuit stations** : deux super sets d'environ 4 tours. Le premier : SkiErg 60 s, wall balls 15–20, poussée de traîneau 20–30 s. Le second : rameur 60 s, burpees broad jumps 8–10, fentes marchées 10–12, farmer's carry 30–45 s.
   - **Sortie longue** : 60 min.
   - Semaine type : force · facile · stations · repos · fractionné · longue · repos.

6. **Tests** : mise à jour de `BundledProgramsTests` (6 programmes) et du validateur (règle des durées, plan et matériel nouveaux).

## Laissé au builder

Consignes et erreurs exactes, valeurs fines des séries et des repos (60/90/120/180 s), icône du plan, positionnement de la semaine type selon les avertissements anti-interférence existants, et mappage facultatif des noms Hevy (« Ski Erg », « Sled Push »…) dans `hevy-exercises.json`.

## Suite

Ouvrir un ticket GitHub pour l'approche B : stations en mètres, jours mixtes course + stations, simulation de course.
