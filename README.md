<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.png">
    <img src="assets/logo.png" width="128" height="128" alt="Logo de Pulse : tracé de pouls en trame de points">
  </picture>
</p>

<h1 align="center">Pulse</h1>

<p align="center">
  <strong>L'application iOS native pour les athlètes hybrides musculation & course à pied.</strong><br>
  Adapte automatiquement la séance du jour à la récupération physiologique réelle mesurée par Apple Santé (HealthKit).
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-iOS%2026%2B-black?style=flat-square&logo=apple" alt="iOS 26+">
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/UI-SwiftUI-007AFF?style=flat-square" alt="SwiftUI">
  <img src="https://img.shields.io/badge/HealthKit-Biom%C3%A9trie-red?style=flat-square" alt="HealthKit">
  <img src="https://img.shields.io/badge/Storage-SwiftData%20%2B%20CloudKit-34C759?style=flat-square" alt="SwiftData">
  <img src="https://img.shields.io/badge/Privacy-100%25%20Local--First-8E8E93?style=flat-square" alt="Privacy First">
  <a href="https://github.com/D-Seonay/pulse/actions/workflows/ci.yml"><img src="https://github.com/D-Seonay/pulse/actions/workflows/ci.yml/badge.svg?branch=master" alt="CI"></a>
</p>

<p align="center">
  <a href="https://apps.apple.com/fr/app/pulse-r%C3%A9cup%C3%A9ration-muscu/id6829265826">
    <img src="site/public/badges/app-store-fr.svg" height="48" alt="Télécharger Pulse - Récupération &amp; Muscu dans l'App Store">
  </a>
</p>

---

## 📑 Sommaire

- [1. Intention & Philosophie](#1-intention--philosophie)
- [2. Les 3 Moments Clés](#2-les-3-moments-clés)
- [3. Moteur Physiologique (PulseRecoveryEngine)](#3-moteur-physiologique-pulserecoveryengine)
- [4. Architecture Technique & Modularisation](#4-architecture-technique--modularisation)
- [5. Arborescence du Projet](#5-arborescence-du-projet)
- [6. Feuille de Route & Reste à Faire](#6-feuille-de-route--reste-à-faire)
- [7. Démarrage Rapide & Développement](#7-démarrage-rapide--développement)
- [8. Tests & Qualité](#8-tests--qualité)
- [9. Confidentialité & Données Santé](#9-confidentialité--données-santé)
- [10. Crédits & Licence](#10-crédits--licence)

---

## 1. Intention & Philosophie

Les pratiquants qui combinent la musculation intensive (programmes Push/Pull/Legs, Haut/Bas, Full Body) et la course à pied font face à un vide d'outillage majeur :
- **Hevy et Strong** ignorent totalement la biométrie et imposent un volume figé.
- **Whoop et Oura** mesurent la récupération mais ne proposent aucun carnet d'entraînement en musculation.
- **Fitbod** tente de deviner la fatigue musculaire sans exploiter les données physiologiques réelles.

**Pulse** fait le pont entre ces mondes : l'application lit les biométries nocturnes issues d'Apple Santé (provenant par exemple d'une Apple Watch ou d'une montre Fitbit synchronisée), calcule un score de récupération scientifiquement éprouvé, et ajuste concrètement la séance de musculation prévue (volume, plafond de RPE, temps de repos, charges).

### Principes Directeurs
- **Transparence totale** : Aucun score magique. L'écran *« Pourquoi ? »* détaille chaque pondération et explicite chaque modification suggérée.
- **Souveraineté de l'athlète** : Une adaptation n'est jamais imposée. L'utilisateur peut à tout instant rétablir la *« Séance d'origine »* en un geste.
- **100% Hors-ligne & Zéro Télémétrie** : Vos données de santé restent sur votre appareil et dans votre conteneur privé iCloud. Aucun serveur tiers, aucun tracker d'analytics.
- **Performance & Clarté** : Saisie d'une série en moins de 4 secondes, interface OLED à contraste élevé, clavier numérique dédié, chrono en Live Activity & Dynamic Island.

---

## 2. Les 3 Moments Clés

```mermaid
flowchart LR
    A["🌅 MATIN<br>Lecture biométrique & Score"] --> B["🏋️‍♂️ SÉANCE<br>Carnet rapide & Live Activity"]
    B --> C["🌙 SOIR<br>Compléments, Calendrier & ACWR"]
```

### 🌅 1. Le Matin (Avant l'entraînement)
- Lecture automatique de la nuit : Variabilité de la Fréquence Cardiaque (VFC / SDNN), Fréquence Cardiaque au repos (FCR) et stades de sommeil (profond, paradoxal / REM).
- Calcul du score de récupération (0 à 100) et classement en 4 états :
  - **Optimal (90–100)** : Pleine forme, surcharge progressive encouragée (+1 répétition ou charge).
  - **Normal (65–89)** : Séance standard conforme à la programmation.
  - **Fatigue modérée (40–64)** : Séance allégée (suppression de la dernière série des exercices d'assistance, RPE max 8, repos prolongé de 30 s).
  - **Surentraînement (< 40)** : Proposition de jour de repos actif ou routine de mobilité douce.
- Mode **Check-in subjectif** : Si moins de deux métriques biométriques sont disponibles, un formulaire rapide (qualité du sommeil, courbatures, motivation) produit un score estimé.

### 🏋️‍♂️ 2. Pendant la Séance (Le Carnet Live)
- Saisie à une main ultra-rapide avec clavier numérique personnalisé intégré.
- Chrono de repos automatisé visible dans la **Dynamic Island** et sur l'écran verrouillé (**Live Activity**).
- Calculateur de disques de fonte instantané selon le matériel déclaré.
- Remplacement d'exercices intelligent (machine occupée, gêne ou douleur) conservant le même plan de mouvement et adaptant la charge équivalente.
- Persistance immédiate : aucune donnée perdue en cas d'extinction inattendue ou de fermeture d'app (bandeau *« Reprendre la séance »*).

### 🌙 3. Après la Séance & Suivi Continu
- Récapitulatif : tonnage total, volume par groupe musculaire sur carte 2D face/dos, estimation du 1RM (formule Brzycki).
- Gestionnaire de compléments (créatine, oméga-3, whey, etc.) : suivi des prises par moment de la journée, suivi du stock restant et rappels locaux.
- **Jauge ACWR** (*Acute:Chronic Workload Ratio*) : ratio de charge aiguë (7 jours) sur charge chronique (28 jours) pour prévenir les blessures (zone optimale entre 0.8 et 1.3).
- **Règles anti-interférence** : prévention des conflits biomécaniques entre les séances lourdes pour les jambes et les sorties de course à pied intenses ou longues.

---

## 3. Moteur Physiologique (`PulseRecoveryEngine`)

Le moteur de calcul est un package Swift pur, déterministe et entièrement testable sans environnement d'exécution complexe.

### Formule du Score Physiologique
Le score global pondère trois piliers dès lors qu'ils sont disponibles :

$$\text{Score} = 0.50 \times \text{Score}_{\text{VFC}} + 0.25 \times \text{Score}_{\text{Sommeil}} + 0.25 \times \text{Score}_{\text{FCR}}$$

- **VFC ($\text{SDNN}$)** : La valeur de la nuit est la moyenne des mesures prises endormi, dans le bloc de sommeil principal (une sieste ou un assoupissement du soir n'y entrent pas). Elle est traitée sous transformation logarithmique naturelle $\ln(\text{SDNN})$ pour normaliser sa distribution, puis comparée à la ligne de base mobile de l'utilisateur : médiane et écart absolu médian (MAD × 1,4826, plancher 0,05) des nuits valides des 14 jours précédents, minimum 5 nuits, pour qu'une nuit aberrante (alcool, maladie, montre mal serrée) ne déplace pas la base. Une nuit dont moins de 2 mesures SDNN tombent dans le sommeil est écartée de la base (nuit trop courte, montre retirée), sauf s'il ne resterait alors pas 5 nuits ; l'écran « Pourquoi » dit sur combien de nuits la base repose et combien ont été écartées. Un $z\text{-score} \ge 0.5$ donne 100/100 ; le score descend ensuite par paliers (80 à $z = -0.5$, 50 à $z = -1.5$) jusqu'au plancher de 10/100, atteint à $z \le -3.1$.
- **Calibration** : La ligne de base est dite prête dès 14 nuits valides sur les 28 derniers jours (nuits peu mesurées comprises) ; une nuit sans montre ne remet donc pas le compteur à zéro. D'ici là, le score est marqué « en calibration » et la surcharge progressive n'est pas proposée.
- **Sommeil** : 70 % la dernière nuit, 30 % la dette de sommeil des 7 dernières nuits. La dernière nuit combine la durée totale par rapport à l'objectif de sommeil du profil (8 h par défaut), pour 70 %, et la part de sommeil profond (cible : 20 % de la nuit), pour 30 % ; sans stades de sommeil, la durée compte seule. La dette est la somme pondérée des écarts à l'objectif : la dernière nuit compte en entier, chaque nuit plus ancienne d'un septième de moins ; un surplus ne rembourse qu'à moitié, une nuit sans données ne compte pas, et la dette n'est jamais négative. Son score descend de 100 (aucune dette) à 0 (une nuit d'objectif entière en retard). Elle s'affiche sur l'écran Nuit (« 3 h 40 de retard sur 7 nuits ») et, quand les nuits d'avant y ajoutent au moins une heure, dans le rappel du coucher.
- **Fréquence cardiaque au repos (FCR)** : La FC la plus basse de la nuit, lue dans la fréquence cardiaque brute : le 5e centile (interpolé) des mesures prises endormi dans le bloc de sommeil principal, au moins 5 mesures entre 35 et 200 bpm (en dehors, une montre qui glisse). À défaut, l'échantillon « FC au repos » d'Apple Santé le plus proche du réveil, plutôt que le dernier de la journée : le score du matin ne bouge plus entre le réveil et midi sans nouvelle nuit. Elle est comparée à la moyenne des 7 jours précédents (minimum 3 valeurs), toujours lue à la même source : chaque nuit garde aussi son échantillon Apple, si bien qu'une nuit trop peu mesurée se compare aux échantillons Apple des nuits d'avant, jamais à leurs minima nocturnes (3 à 8 bpm plus bas). Une nuit « FC la plus basse » sans assez de nuits de même source se compare par son échantillon Apple ; sans 3 valeurs comparables, la FCR manque ce jour-là. L'écran « Pourquoi » dit d'où vient la valeur. Égale ou plus basse, elle donne 100/100 ; chaque battement au-dessus de la ligne de base coûte 8,5 points jusqu'à $+7\text{ bpm}$, puis le score chute à 0 dès $+11\text{ bpm}$.
- **Ressenti du matin** : Le check-in de trois questions est aussi accepté quand le score est mesuré, depuis l'écran « Pourquoi », et enregistré à côté. Il ajoute un dixième de l'écart entre son score et le score mesuré, plafonné à ± 5 points et affiché à part de la formule ; il peut faire baisser la catégorie (et alléger la séance), jamais la faire monter : un meilleur ressenti s'arrête au plus haut score entier de la catégorie (64 en fatigue modérée), pour que le score affiché, arrondi, n'en sorte pas non plus. Un jour rouge ne passe jamais au vert. Il se donne jusqu'à midi. Plus tard : après 30 jours de check-ins, mesurer l'écart moyen ressenti / mesuré pour ajuster les poids dans une fourchette bornée.
- **Renormalisation dynamique** : Si un seul facteur manque (ex. pas de VFC cette nuit-là), les poids restants sont recalculés proportionnellement (50% / 50%). Avec moins de deux facteurs, le check-in subjectif prend le relais.
- **Figement à midi** : Le score est recalculé à chaque nouvelle donnée jusqu'à midi ; la première passe après midi applique une dernière fois les données du moment, puis le fige pour la journée.

---

## 4. Architecture Technique & Modularisation

Le projet applique une séparation stricte des responsabilités. Le cœur métier et le moteur d'adaptation ne dépendent d'aucun framework d'UI ou de stockage externe.

```mermaid
graph TD
    PulseApp["📱 App Pulse (SwiftUI)"]
    PulseWidgets["🔲 PulseWidgets (Live Activities / Widgets)"]
    PulseFeatures["🧩 PulseFeatures (Today, Train, Plan, Stats, Supplements)"]
    PulseDesignSystem["🎨 PulseDesignSystem (Tokens, Cartes, SVG MuscleMap)"]
    PulsePersistence["💾 PulsePersistence (SwiftData + CloudKit)"]
    PulseContent["📚 PulseContent (80 Exercices & Programmes JSON)"]
    PulseHealth["❤️ PulseHealth (HealthKit / Reader / Mocks)"]
    PulseRecoveryEngine["⚙️ PulseRecoveryEngine (Moteur de calcul & ACWR)"]
    PulseDomain["🧱 PulseDomain (Entités pures, Value Types)"]

    PulseApp --> PulseFeatures
    PulseApp --> PulseHealth
    PulseApp --> PulsePersistence
    PulseApp --> PulseContent
    PulseWidgets --> PulseDomain
    PulseWidgets --> PulseDesignSystem
    PulseFeatures --> PulseDesignSystem
    PulseFeatures --> PulseDomain
    PulseFeatures --> PulseRecoveryEngine
    PulseHealth --> PulseDomain
    PulseRecoveryEngine --> PulseDomain
    PulsePersistence --> PulseDomain
    PulseContent --> PulseDomain
```

| Module / Package | Rôle & Dépendances |
| :--- | :--- |
| **`PulseDomain`** | Définitions pures (aucun import Apple sauf `Foundation`). Entités : `NightSample`, `Factor`, `RecoveryCategory`, `TimedSample`. |
| **`PulseRecoveryEngine`** | Algorithmes physiologiques purs, calculs ACWR, scénarios de charge, ajustements de volume. Testé sur fixtures JSON. |
| **`PulseHealth`** | Abstraction d'Apple Santé via le protocole `HealthReading`. Fournit `HealthKitReader` (production) et `StubHealthReader` (développement & tests). |
| **`PulsePersistence`** | Modèles SwiftData, synchronisation CloudKit privée, export de données (JSON / CSV), purge complète. |
| **`PulseContent`** | 80 exercices et 4 programmes types intégrés au bundle en JSON statique bilingue (FR/EN) avec versionnage stable. |
| **`PulseDesignSystem`** | Système de design natif : thèmes noir profond et ambre/opale, cartes verre obsidienne, silhouettes musculaires vectorielles SVG 2D. |
| **`PulseFeatures`** | Écrans SwiftUI modulaires assemblés par onglets : *Aujourd'hui*, *Entraîner*, *Planning*, *Statistiques*, *Profil*. |
| **`PulseWatchLink`** | Messages versionnés entre l'iPhone et la montre (état de la séance, commandes, compte rendu), codec, pas de la couronne, textes affichés et parlés, machine d'état de la montre. Aucune dépendance : testé sans simulateur. |
| **`PulseWatch` (App montre)** | App Apple Watch intégrée à l'app iPhone : suit une séance démarrée sur l'iPhone, valide les séries et mesure la FC dans une séance HealthKit. |
| **`Pulse` (App)** | Point d'entrée de l'application, injection de dépendances racine (`AppDependencies`), navigation. |

---

## 5. Arborescence du Projet

```text
fitness/
├── Makefile                          # Commandes standardisées de test et lint
├── .swiftlint.yml                    # Règles strictes SwiftLint
├── Pulse.xcodeproj                   # Projet principal Xcode
├── Pulse/                            # Cœur de l'application iOS
│   ├── PulseApp.swift                # Point d'entrée (@main)
│   ├── AppDependencies.swift         # Composition root & injection de dépendances
│   ├── Diagnostics/                  # Écran de diagnostic HealthKit & état initial
│   └── Assets.xcassets/              # Ressources graphiques & icône d'app
├── Packages/
│   ├── PulseDomain/                  # Entités et règles métier pures
│   ├── PulseRecoveryEngine/          # Moteur de score, ACWR, fixtures de test
│   └── PulseHealth/                  # Abstraction et implémentation HealthKit
├── PulseTests/                       # Tests d'intégration et modèles d'application
├── docs/
│   └── superpowers/
│       ├── specs/                    # Spécifications de conception (V1, M2...)
│       └── plans/                    # Plans d'implémentation détaillés par jalon
├── ci_scripts/
│   └── ci_post_clone.sh              # Script de configuration pour Xcode Cloud
└── assets/                           # Maquettes et vecteurs graphiques
```

---

## 6. Feuille de Route & Reste à Faire

### Où en est l'app

**1.0.6** est en ligne sur l'App Store depuis le 03/12/2026, en français et en anglais. Le dépôt est en **1.0.7**, la version en cours, dont les builds partent sur TestFlight.

Ce qui a changé depuis la 1.0.3 (le détail est dans [docs/app-store/fiche.md](docs/app-store/fiche.md), « Nouveautés ») :

| Version | Ce qu'elle apporte |
| :---: | :--- |
| **1.0.4** | Séance en direct repensée (série à faire mise en avant, anneau de progression par exercice), balayage d'une série pour la valider ou la supprimer, séries suivies dans la Dynamic Island et sur l'écran verrouillé. |
| **1.0.5** | Journal du soir et Carnet, objectif de sommeil et rappel de coucher, progression plus fine (reprise allégée, plateau), objectifs par série, records à 1, 3, 5, 8, 10 et 12 répétitions, onglet Séances des statistiques, partage en image ou en sticker, raccourcis Siri, export GPX et records de course, rappel de photo de corps. |
| **1.0.6** (en ligne) | Pulse en anglais (app, Siri, widgets, annonces vocales, bibliothèque d'exercices), fractionné guidé avec annonces vocales, kilos ou livres et kilomètres ou miles, rattrapage d'une séance manquée, « Je n'ai pas de montre », astuces sur les gestes cachés, une icône par exercice. |
| **1.0.7** (en cours) | Apparence Clair, Sombre ou Système, minuteur de repos en plein écran et son de fin de repos, pastille « Collagène », dose d'un complément selon le poids, illustration animée de chaque exercice. |

Le site vitrine ([pulserecovery.app](https://pulserecovery.app), dossier `site/`) existe en français et en anglais (`/en`) ; la politique de confidentialité et l'assistance (`docs/`) aussi.

| Jalon | Intitulé | Statut | Ce qui est livré |
| :---: | :--- | :---: | :--- |
| **M1** | Fondations et moteur | ✅ | Packages, moteur physiologique, lecture Apple Santé, agrégateur nocturne, diagnostics, CI Xcode Cloud. |
| **M2** | Données et contenu | ✅ | SwiftData + CloudKit, 84 exercices et 4 programmes en JSON, export et suppression RGPD. |
| **M3** | Onboarding et accueil | ✅ | Design system, onboarding, score du jour, check-in, écran Pourquoi, ajustements de séance, notification du matin, widgets. |
| **M4** | Programmes et séance live | ✅ | Bibliothèque, éditeur de programmes, import Hevy, records, carnet live, chrono, Live Activity, échauffement, disques, remplacement, séance passée, écriture dans Santé. |
| **M5** | Compléments | ✅ | Prises par moment, stock, rappels avec « Pris », écriture dans Santé. |
| **M6** | Planning et anti-interférence | ✅ | Courses lues depuis Santé, semaine datée, série, calendrier, 3 règles jambes / course, décharge ACWR, widgets sur données réelles. |
| **M7** | Statistiques et profil | ✅ | Onglet Stats (charge, biométrie, muscles, assiduité, records), profil, poids, réglages, Mes données. |
| **M8** | App Store | ✅ | Données Santé gardées sur l'iPhone, manifestes de confidentialité, pages publiques, passe d'accessibilité, icône, publication. |
| **V2a** | Course GPS | ✅ | Course suivie dans l'app, tracé, annonces vocales, Live Activity. |
| **V2b** | Photos | ✅ | Photos de séance (iCloud), photos de corps sous Face ID (iPhone seulement). |
| **V2** | Sommeil et finitions | ✅ | Phases de sommeil et écran Nuit, passe UI/UX, silhouette homme / femme, séries dans la Dynamic Island. |

### Reste à développer

Relevé des « suivis connus » des PR et des revues. Chaque point est à revérifier avant d'être pris.

**Fonctionnalités laissées pour une passe suivante**
- [x] Valider une série depuis la Live Activity.
- [x] Appliquer le thème choisi aux widgets.
- [x] Barre de reprise compacte en `tabViewBottomAccessory`.
- [x] Sélection au doigt dans les graphiques des Stats.
- [x] Cases du calendrier mensuel cliquables.
- [x] Désarchiver un complément.
- [x] L'incrément choisi en séance est enregistré dans les réglages de l'exercice, comme l'échauffement : il vaut pour les séances suivantes.

**Course GPS**
- [x] Double écriture possible dans Santé quand `finishWorkout` renvoie nil, iPhone verrouillé.
- [x] Une course interrompue sans aucun point GPS retenu est enregistrée avec environ 0 min.
- [x] Le compteur d'annonces vocales ne revient pas à zéro si iOS perd un rappel de fin de parole.
- [x] Le sous-titre « · aujourd'hui » de la tuile course suit la semaine type, pas les déplacements.
- [x] Localisation approximative : l'écran affiche « Signal faible » sans dire pourquoi.
- [x] La flèche de localisation peut rester dans la barre d'état hors course (session d'arrière-plan à vérifier).

**Photos**
- [x] Un index de photos de corps abîmé donne un écran vide, sans moyen de le réparer (rien n'est perdu).
- [x] Les photos d'une séance abandonnée pendant l'ajout restent dans iCloud.
- [x] L'export général charge toutes les images dans un même contexte SwiftData (mémoire).
- [x] Doublure de Face ID pour les tests d'interface.

**Sommeil et écran Nuit**
- [x] La légende des Stats liste Profond / Léger / Paradoxal dès qu'une barre a des phases.
- [x] Une ligne de répartition à 0 min garde une petite barre.
- [x] Le reste « sans phase » d'une nuit à phases est dessiné dans la rangée Léger.
- [x] Le résumé VoiceOver du graphique ne cite que la part de profond.
- [x] Le rattrapage fait une lecture SwiftData par nuit.
- [x] La tuile Sommeil suit 14 jours, pas les 60 du cache.

**Planning, décharge et séance**
- [x] Un déplacement ou un refus dans le Planning peut croiser le passage du jour (pas de file d'attente).
- [x] Les exercices ajoutés ou remplacés pendant une décharge ne prennent pas les −10 %.
- [x] Les rappels de compléments lisent la semaine type, pas les déplacements.
- [x] Le texte de zone du widget Semaine est toujours vert.
- [x] Deux bandeaux « Reprendre » peuvent s'afficher sur l'onglet Séance.
- [x] Après « Continuer », un second oubli dans la même ouverture de l'app ne redemande rien.
- [x] Les sorties vélo n'apparaissent pas dans la grille d'assiduité.

**Technique**
- [x] `ProfileRepository.update` atomique pour les six écritures du profil.
- [x] Remplir les catalogues `Localizable.xcstrings` : Stats, Planning, Compléments et Nuit, synchronisés depuis les chaînes extraites par le compilateur.
- [x] Test instable : `BodyPhotosModelActionsTests.relockWhileTheArchiveIsWrittenDiscardsIt`.
- [x] Petits nettoyages : boutons et sélecteurs en double, tests de câblage de la course côté app, libellés absents du catalogue ProfileFeature, `TestImages` copié dans plusieurs cibles.

### Hors code

- [ ] Déployer les schémas CloudKit **V5** (tracés de course) et **V6** (photos de séance) en production. V7 (sommeil) est local et n'a rien à déployer.
- [ ] Créer le workflow Xcode Cloud « Tests » (plan de test `Pulse` sur simulateur iOS, étapes dans [docs/ci/xcode-cloud-tests.md](docs/ci/xcode-cloud-tests.md)), puis corriger ou désactiver avec un ticket ce qui est rouge au premier passage. Jamais lancés jusqu'ici : les tests d'interface `LiveSessionResumeUITests` (dont le repos en plein écran), `SupplementsUITests` (dont la pastille « Collagène »), `AccessibilityAuditUITests`, et dans `PulseTests` les tests de câblage de la course (`SessionIntentWiringTests`, fin d'`AppRootModelTests`) et `restEndPlaysThePulseSound`.
- [ ] Faire les vérifications sur iPhone listées dans les PR #22 (course), #23 (photos), #24 (passe UI/UX), #26 (Nuit), #40 (Dynamic Island), #43 et #78 (partage) et #79 à #84 (passe « reste à faire »).
- [ ] Faire pointer les épingles Pinterest vers la fiche App Store au lieu de la page support.

---

## 7. Démarrage Rapide & Développement

### Prérequis
- **macOS** avec **Xcode 26+** installé.
- **Swift 6** activé.
- [SwiftLint](https://github.com/realm/SwiftLint) pour la vérification du style de code :
  ```bash
  brew install swiftlint
  ```

### Installation
1. Clonez le dépôt :
   ```bash
   git clone https://github.com/D-Seonay/fitness.git
   cd fitness
   ```
2. Ouvrez le projet dans Xcode :
   ```bash
   open Pulse.xcodeproj
   ```

### Commandes Utiles (`Makefile`)

Le projet inclut un `Makefile` à la racine pour automatiser les tâches régulières :

```bash
# Lancer l'ensemble des validations (lint + tests packages + tests app)
make test

# Lancer uniquement les tests unitaires ultra-rapides des packages Swift (sans simulateur)
make test-packages

# Lancer le plan de test Pulse sur le simulateur iPhone (PulseTests, PulseUITests et tests des packages)
make test-app

# Le même sans les tests d'interface
make test-app PLAN=PulseUnit

# Vérifier la conformité du code avec SwiftLint en mode strict
make lint

# Compiler l'app (et les tests) pour le simulateur iPhone, sans le lancer
make build-app

# Compiler l'app Apple Watch seule pour le simulateur watchOS, sans le lancer
make build-watch

# Compiler en Release, après avoir vérifié que les versions de l'app, des widgets et de la montre concordent
make build-release
```

`make test-packages` lance aussi les tests de `PulseWatchLink`.

### Développement sans Apple Watch ni Montre Connectée
Pour tester le comportement de l'application sur simulateur ou sans capteur réel, `AppDependencies.preview()` et `StubHealthReader` injectent des profils de données pré-enregistrés :
- `typicalNight` (nuit complète, récupération optimale).
- `outOfRangeSDNN` (valeurs atypiques).
- Scénarios de tests disponibles dans `PulseRecoveryEngine/Tests/.../Fixtures/`.

### Développement sans Apple Watch (l'app montre)
L'app montre suit une séance démarrée sur l'iPhone. Presque tout se vérifie sans montre :
- **Logique pure** : `swift test --package-path Packages/PulseWatchLink` (codec, couronne, textes, machine d'état) et `swift test --package-path Packages/PulseFeatures` (service de séance, passation Santé), avec des doublures de la montre.
- **Montre simulée sur l'iPhone** (build Debug seulement) : Profil › Mes données › Outils de développement › Données (debug) › Apple Watch › Montre simulée. Elle envoie les mêmes commandes que la vraie montre, par le même chemin que le pont WatchConnectivity : Live Activity, notification, passation Santé et rattrapage se voient sans montre.
- **Simulateurs jumelés** : jumeler un iPhone 17 et une Apple Watch dans Xcode (Window › Devices and Simulators), lancer les schémas `Pulse` et `PulseWatch`. Sans iPhone, la montre démarre sur des données de démonstration avec l'argument de lancement `-PulseWatchDemo` (`idle` ou `set`), comme dans `PulseWatchUITests`.
- **Vraie montre** : seule elle vérifie la vibration poignet baissé, la FC réelle, l'entraînement unique dans Santé, la suppression depuis l'iPhone et la batterie. La liste est dans [`docs/app-store/verification-apple-watch.md`](docs/app-store/verification-apple-watch.md).

---

## 8. Tests & Qualité

Pulse applique les plus hauts standards de rigueur logicielle :
- **Swift Testing (`import Testing`)** : Utilisation exclusive du nouveau framework de test natif Swift (`@Test`, `@Suite`, tests paramétrés `#expect`).
- **Fixtures Physiologiques** : Le moteur est validé contre des jeux de données réels sérialisés au format JSON (`bonne-nuit.json`, `mauvaise-nuit.json`, `vfc-manquante.json`, `huit-nuits.json`, etc.).
- **Plans de test** : le schéma `Pulse` lance `Pulse.xctestplan` (tous les tests, par défaut) ou `PulseUnit.xctestplan` (les mêmes sans les tests d'interface). Les tests unitaires y tournent en français, région France, fuseau Europe/Paris ; les tests d'interface posent eux-mêmes leur langue et leur fuseau.
- **Intégration Continue (CI)** : À chaque pull request et à chaque push sur `master`, **GitHub Actions** (`.github/workflows/ci.yml`) lance `make lint`, `make test-packages`, `make build-release` et `make build-app` (compilation Debug de l'app et de toutes ses cibles de test, sans simulateur), sur le même Xcode que les builds envoyés à TestFlight, et, pour le site, `npm ci`, le lint, le typage, les tests Vitest et le build. Un premier job trie les fichiers modifiés : les jobs de l'app ne tournent pas pour un changement limité au site ou à la documentation, et inversement. SwiftLint est figé à la version de `.swiftlint-version`, installée par `scripts/install-swiftlint.sh` sur GitHub Actions comme sur Xcode Cloud. Les tests de la cible app et les tests d'interface demandent un simulateur : ils reviennent à **Xcode Cloud**, qui exécute `ci_scripts/ci_post_clone.sh` (SwiftLint en mode strict, à la même version) après le clonage, puis, dans le workflow « Tests » à créer dans Xcode ou App Store Connect, lance le plan `Pulse` sur simulateur et échoue si un test échoue : voir [docs/ci/xcode-cloud-tests.md](docs/ci/xcode-cloud-tests.md). Les builds TestFlight sont archivés et envoyés depuis le poste de développement.

Quels tests tournent où :

| Tests | Sur un Mac | GitHub Actions | Xcode Cloud |
| :--- | :--- | :--- | :--- |
| SwiftLint `--strict` | `make lint` | `make lint` | `ci_post_clone.sh`, avant chaque build |
| Packages sous macOS (`swift test`, sans `PulseHealth`, qui ne vise qu'iOS) | `make test-packages` | `make test-packages` | Non |
| Compilation Release de l'app | `make build-release` | `make build-release` | Non |
| Compilation Debug de l'app et des cibles de test (`PulseTests`, `PulseUITests`, packages, `PulseHealthTests` compris), sans rien exécuter | `make build-app` | `make build-app` | Non |
| Site (`site/`) : lint, typage, Vitest, build | `npm run lint`, `typecheck`, `test`, `build` | Job « Site » | Non |
| Site : Playwright | `npm run e2e` | Non | Non |
| Packages sur simulateur iOS (les 20 cibles de test) | `make test-app` | Non | Workflow « Tests », plans `Pulse` et `PulseUnit` |
| `PulseTests` (app hôte) | `make test-app` | Non | Workflow « Tests », plans `Pulse` et `PulseUnit` |
| `PulseUITests` (tests d'interface) | `make test-app` | Non | Workflow « Tests », plan `Pulse` seulement |

---

## 9. Confidentialité & Données Santé

- **Local-First** : Pulse est conçu pour être utilisable à 100% sans connexion réseau.
- **Zéro Serveur / Zéro Tiers** : Aucune donnée biométrique ne transite sur des serveurs privés ou des plateformes tierces d'analytics.
- **Sauvegarde Chiffrée** : Si iCloud est activé, la synchronisation s'effectue exclusivement dans le conteneur CloudKit privé de l'utilisateur, inaccessible aux tiers et aux créateurs de l'application.
- **Droit à l'oubli** : Un bouton de purge totale permet d'effacer immédiatement l'intégralité des données locales et synchronisées en conformité avec le RGPD.

> [!NOTE]  
> **Avertissement de non-dispositif médical :** Pulse est un outil d'assistance à la planification sportive et de bien-être physique. Il ne constitue pas un dispositif médical et ne fournit aucun diagnostic, traitement ou conseil de posologie médicamenteuse.

---

## 10. Crédits & Licence

- **Conception et Développement** : Mathéo Delaunay.
- **Cartographie Musculaire** : Silhouettes vectorielles adaptées de [MuscleMap](https://github.com/musclemap) (Licence MIT).
- **Environnement de développement** : Conçu avec [T3 Code](https://t3.codes).

*Projet sous licence propriétaire — Tous droits réservés.*
