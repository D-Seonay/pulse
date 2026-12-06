# Pulse — fiche App Store Connect

Document à recopier dans App Store Connect. Version de l'app : 1.0.6 (le numéro de build est attribué à l'envoi). La 1.0.6 (10) a été soumise à la revue le 3 décembre 2026 avec les textes de ce document. Historique : 1.0.3 (3) soumise le 24 novembre 2026, puis 1.0.4 (3) soumise le même soir. Dernière relecture contre le code : 28 novembre 2026, `master` à `98ce71c` (jusqu'à la PR #114).

Si le code change (nouveau service, nouvelle donnée envoyée hors de l'iPhone, nouvelle analytics), reprends ce document et la politique de confidentialité avant de soumettre : chaque phrase doit rester vraie pour le build envoyé.

## 1. Confidentialité de l'app

**Réponse à donner : « Données non collectées »** (Data Not Collected).

Justification, en deux phrases : Pulse n'a aucun serveur et n'envoie aucune donnée à son développeur ni à un tiers, aucun SDK d'analyse ou de publicité n'est embarqué. Pulse n'écrit jamais dans iCloud les valeurs lues dans Apple Santé : elles restent dans un magasin local de l'iPhone, et ce que l'utilisateur saisit ou ce que Pulse calcule ne se synchronise que dans le CloudKit privé de l'utilisateur, que le développeur ne peut pas lire.

La position sert seulement pour une course que l'utilisateur lance : sur l'écran de départ, app ouverte, pour vérifier le signal GPS avant de partir, puis pendant la course. La distance et le tracé simplifié restent sur l'iPhone, dans son iCloud privé et dans Apple Santé. Ils ne sont envoyés ni au développeur ni à un tiers : la réponse « Données non collectées » reste vraie.

Les photos de séance sont du contenu créé par l'utilisateur : elles se synchronisent dans son iCloud privé avec la séance et font partie de son export CSV. Les photos de corps ne quittent jamais l'iPhone : ni iCloud, ni sauvegarde, ni export général ; seul l'utilisateur peut les exporter, vers Fichiers. Aucune image n'est envoyée au développeur ni à un tiers, et les métadonnées (dont la position) sont retirées de chaque image : la réponse « Données non collectées » reste vraie.

L'export GPX d'une course (1.0.5) est un fichier que l'utilisateur crée et partage lui-même par la feuille de partage : il contient la position GPS de la course, Pulse ne l'envoie nulle part et l'efface quand on quitte le détail de la course. Les raccourcis Siri (App Intents) s'exécutent sur l'iPhone, sans serveur de Pulse. La demande de note (`requestReview` de StoreKit) est affichée par iOS ; Pulse n'en reçoit rien. La réponse « Données non collectées » reste vraie.

Les rapports de plantage et de lenteur de MetricKit (livrés par iOS au lancement qui suit le problème) restent sur l'iPhone, hors sauvegarde, sans le texte libre des exceptions (`composedMessage`, `arguments`), dans Profil > Paramètres > À propos > Diagnostic. Pulse ne les envoie jamais : l'utilisateur peut en partager un lui-même, par la feuille de partage (un mail à l'assistance, par exemple). Cet envoi facultatif, ponctuel et fait par l'utilisateur entre dans les cas de divulgation facultative d'Apple : la réponse « Données non collectées » reste vraie.

À coller si le champ « Notes » existe : *Pulse has no server and no analytics SDK. Pulse never writes Apple Health values to iCloud: they stay in an on-device store that is never synced. User-entered data and scores computed by Pulse sync only to the user's own private iCloud (CloudKit private database), which the developer cannot access. Location is used only for a run the user starts: on the run's start screen, in the foreground, to check the GPS signal before the run, then during the run. The run's distance and simplified route stay on the iPhone, in the user's private iCloud and in Apple Health, and are never sent to the developer or a third party. Profile values proposed from Apple Health during onboarding (sex, birth date, height, weight) are saved only once the user validates them in the profile form, as user-entered data. Session photos sync only to the user's private iCloud with their workout and are part of the user's own CSV export. Body photos never leave the iPhone (no iCloud, no device backup, not in the app's general export); only the user can export them, to the Files app. No image is ever sent to the developer or a third party, and metadata such as location is removed from every image.*

Cohérence avec le build :
- `Pulse/PrivacyInfo.xcprivacy` et celui de l'extension widgets : `NSPrivacyTracking` faux, aucun domaine de suivi, `NSPrivacyCollectedDataTypes` vide, API `UserDefaults` avec deux raisons. `CA92.1` : les réglages locaux de l'app sont dans `UserDefaults.standard` (le coucher déduit des nuits, le rappel de photo ou la demande de note de la 1.0.5, par exemple ; les autres suites nommées ne servent qu'aux tests d'interface en debug). `1C8F.1` : l'app et l'extension des widgets ouvrent les préférences du groupe d'apps `group.fr.seonay.pulse` (`WidgetThemeStore` et `WidgetUnitsStore`, pour le thème et l'unité de poids des widgets et des Live Activities) ; les widgets lisent aussi un fichier de ce groupe. `make lint` vérifie ces deux raisons dans les deux manifestes (`scripts/check-privacy-manifests.sh`).
- `Pulse/Pulse.entitlements` porte `aps-environment` (capacité Push Notifications) : CloudKit s'en sert pour ses notifications silencieuses, qui importent les écritures d'un autre appareil sans rouvrir l'app (mode d'arrière-plan `remote-notification`). Pulse n'envoie aucune notification push lui-même et n'a pas de serveur : la réponse « Données non collectées » reste vraie. Le fichier porte `development`, comme Xcode l'écrit ; la signature de distribution le remplace par `production`, à contrôler sur l'archive (`codesign -d --entitlements - Pulse.app`). `make lint` vérifie la présence du droit.
- Texte d'autorisation de lecture d'Apple Santé (`NSHealthShareUsageDescription`, en français dans `Pulse/Info.plist`, en français et en anglais dans `Pulse/InfoPlist.xcstrings`) : il cite tout ce que `HealthKitTypes.read` demande (sommeil, variabilité et fréquence cardiaques, entraînements avec leur distance et leur tracé, poids, masse grasse, taille, date de naissance, sexe) et dit, comme la politique de confidentialité, que ce qui est lu dans Apple Santé reste sur l'iPhone alors que ce que l'utilisateur saisit ou valide et les scores calculés se synchronisent par son iCloud privé. Si un type lu s'ajoute, reprends ce texte et la politique.
- `PrivacyInfo.xcprivacy` relu pour la course GPS : la localisation, la voix et la séance d'entraînement ne sont pas des API à raison déclarée. Rien à ajouter.
- `PrivacyInfo.xcprivacy` relu pour les photos : l'appareil photo, le sélecteur de photos, Face ID et la protection des fichiers ne sont pas des API à raison déclarée. L'index JSON garde les dates des photos de corps ; seule sa réparation (index abîmé) lit la date de création des fichiers du conteneur de l'app, d'où `NSPrivacyAccessedAPICategoryFileTimestamp` avec la raison `C617.1`, déclarée dans le manifeste de l'app.
- `PrivacyInfo.xcprivacy` relu pour la 1.0.5 : les raccourcis Siri (App Intents), l'export GPX et `requestReview` ne sont pas des API à raison déclarée, et aucun ne demande de clé dans `Info.plist` (les App Shortcuts n'ont pas besoin de `NSSiriUsageDescription`). Rien à ajouter.
- `PrivacyInfo.xcprivacy` relu pour les rapports MetricKit : `MXMetricManager` n'est pas une API à raison déclarée, et la date de réception d'un rapport est lue dans le nom de son fichier, pas dans ses attributs. Aucune donnée collectée : rien à ajouter.
- `Pulse/Info.plist` : `NSCameraUsageDescription`, `NSFaceIDUsageDescription` et `NSPhotoLibraryAddUsageDescription` (enregistrer une photo de séance dans Photos, sur demande seulement). Pas de `NSPhotoLibraryUsageDescription` : le sélecteur de photos d'iOS ne donne à l'app que les images choisies. `make lint` vérifie ces clés et l'absence du mode `workout-processing` (`scripts/check-info-plist.sh`).
- Pas d'e-mail ni de compte : « Connexion requise » reste décoché.
- **URL de la politique de confidentialité** : `https://pulserecovery.app/confidentialite`

## 2. Classification (questionnaire de classification par âge)

Les intitulés d'Apple changent d'une année à l'autre : si un intitulé ne correspond pas, retiens l'intention. À contrôler sur le formulaire affiché.

| Thème | Réponse |
| :--- | :--- |
| Contrôles dans l'app (contrôle parental, vérification de l'âge) | Aucun |
| Accès illimité au web | Non |
| Contenu généré par les utilisateurs, messagerie, discussion | Non |
| Publicité | Non |
| Achats intégrés, loot boxes, jeux d'argent | Non (StoreKit ne sert qu'à la demande de note, aucun achat) |
| Violence, contenu sexuel, nudité, horreur, alcool, tabac, drogues | Aucun |
| Humour cru, thèmes matures, simulation de jeux d'argent | Aucun |
| Informations médicales ou de traitement | Non : Pulse ne diagnostique rien et n'est pas un dispositif médical |
| Santé et bien-être (sujets) | Oui, à titre de suivi de forme physique : entraînement, récupération, compléments sans dose conseillée |

Apple en déduit la tranche d'âge : accepte celle qu'il calcule (ne la force pas à la baisse). L'app n'est pas un dispositif médical, ne se présente pas comme tel et le dit à l'onboarding et dans Paramètres.

Autres cases :
- Cible : iPhone.
- Tarif et disponibilité : à décider par Mathéo.
- Statut d'opérateur au titre du règlement européen sur les services numériques (DSA) : à déclarer dans App Store Connect avant de proposer l'app dans l'Union européenne. Les coordonnées d'un opérateur sont affichées publiquement sur la fiche : choisis ce que tu acceptes d'y montrer.

## 3. Chiffrement

**Exempt.** `ITSAppUsesNonExemptEncryption` vaut `false` dans `Pulse/Info.plist` : Pulse n'utilise que le chiffrement fourni par le système (HTTPS d'iOS, CloudKit). À la question d'App Store Connect sur le chiffrement, la réponse découle de cette clé et aucun document de conformité n'est à fournir.

## 4. Notes pour la revue

À coller dans « Notes » de la section Informations de revue. Laisser « Connexion requise » décoché : il n'y a pas de compte. Le bloc anglais est celui collé pour la 1.0.6 (10), soumise à la revue le 3 décembre 2026 ; il fait 3 534 caractères. Depuis la 1.0.6, l'app suit la langue de l'appareil (anglais par défaut) : les intitulés y sont en anglais, le français entre parenthèses (limite d'App Store Connect : 4 000). Garder cette marge en le modifiant.

### English (pasted in App Review notes)

```
Pulse is a fitness and recovery app in English and French: it follows the device language, with English as the fallback (labels below are given in English, French in parentheses). There is no account, no sign-in and no server.

HEALTH DATA
Pulse reads from Apple Health: sleep, HRV (SDNN), resting heart rate, heart rate, workouts (all activity types, counted in training load), body mass, body fat and, once at onboarding to prefill the profile, height, date of birth and sex. It writes: strength workouts (with estimated active energy), runs recorded with Pulse (GPS distance and route) and supplement intakes. Every permission is optional.

LOCATION AND BACKGROUND MODES
Location ("While Using the App") is used only for a run the user starts in Pulse: to check GPS on the run's start screen, then to measure distance and draw the route. The "location" background mode keeps that run tracking while the screen is locked, until the run ends. The "audio" mode is only for spoken announcements during a run (each kilometre, and each block of a guided interval run). Without location, a run records time only. GPX export happens only when the user taps "Export as GPX".

CAMERA, PHOTOS AND FACE ID
Camera on demand only; imports use the system photo picker. A workout photo is saved to Photos only via "Save Image" in the share sheet. Body photos stay on the device, locked by Face ID or the passcode. Metadata, including location, is removed from every image.

PRIVACY (guideline 5.1.3)
Values read from Apple Health stay in an on-device store and are never written to iCloud. The user's private iCloud database only holds what the user types and what Pulse computes (workouts, runs and their simplified route, supplements, program, check-ins, evening journal, scores, workout photos). Body photos never leave the iPhone. No analytics, no advertising, no third-party SDK, nothing sent to the developer. Details: https://pulserecovery.app/confidentialite. Support: https://pulserecovery.app/support. Export and full erase: Profile > My data.

NOTIFICATIONS, SIRI AND RATINGS
All notifications are optional (rest timer, morning score, check-in reminder, supplement, bedtime and body photo reminders). Siri shortcuts give the score, an exercise's estimated 1RM, this month's records and this week's workouts, start a workout or a run and log a supplement; the score, the training answers and the supplement intake require the device to be unlocked. Pulse asks for a rating at most once per version, after the 5th workout or a new record, never during a workout or a run.

THE REVIEW DEVICE HAS NO HEALTH DATA, WHICH IS EXPECTED
The recovery score needs several nights of sleep, HRV and resting heart rate from an Apple Watch or similar. Without them, Today shows a calibration or check-in state (three questions) instead of a measured score. This is normal, not an error.

HOW TO SEE THE MAIN FEATURES WITHOUT HEALTH DATA
1. First launch: tap "Continue without a watch" (Continuer sans montre) or allow Apple Health as you wish, then fill in the short profile and goals screens.
2. Live workout: "Train" tab (Séance) > "Free workout" (Séance libre), add an exercise and log sets. Rest timer and recap work without Health data.
3. Supplements: Profile > "Supplements" > "Add a supplement", then "Taken". Pulse never suggests a dose.
4. Run: "Train" > "Run", allow location, then "Go". Distance needs GPS outdoors.
5. Export and delete: Profile > "My data".

Pulse is not a medical device; the notice appears at onboarding and in Settings.
```

### Français (même contenu, pour mémoire)

```
Pulse est une app de forme et de récupération en français. Il n'y a ni compte, ni connexion, ni serveur.

DONNÉES DE SANTÉ
Pulse lit dans Apple Santé : le sommeil, la VFC (SDNN), la fréquence cardiaque au repos, la fréquence cardiaque, les entraînements (tous types, comptés dans la charge), le poids, la masse grasse et, une seule fois à l'accueil pour préremplir le profil, la taille, la date de naissance et le sexe. Pulse écrit : les séances de musculation (avec l'énergie active estimée), les courses faites avec Pulse (distance GPS et tracé) et les prises de compléments. Chaque autorisation est facultative.

LOCALISATION ET MODES D'ARRIÈRE-PLAN
La localisation (« Lorsque l'app est active ») ne sert qu'à une course lancée dans Pulse : vérifier le GPS sur l'écran de départ, puis mesurer la distance et tracer le parcours. Le mode d'arrière-plan « location » garde le suivi écran verrouillé jusqu'à la fin de la course. Le mode « audio » ne sert qu'aux annonces vocales des kilomètres. Sans localisation, la course n'enregistre que le temps. L'export GPX n'a lieu que si l'utilisateur touche « Exporter en GPX ».

CAMÉRA, PHOTOS ET FACE ID
Caméra seulement à la demande ; l'import passe par le sélecteur de photos du système. Une photo de séance n'est enregistrée dans Photos que par « Enregistrer l'image » dans la feuille de partage. Les photos de corps restent sur l'appareil, verrouillées par Face ID ou le code. Les métadonnées, dont la position, sont retirées de chaque image.

CONFIDENTIALITÉ (règle 5.1.3)
Les valeurs lues dans Apple Santé restent dans un stockage local et ne sont jamais écrites dans iCloud. La base iCloud privée de l'utilisateur ne contient que ce qu'il saisit et ce que Pulse calcule (séances, courses et leur tracé simplifié, compléments, programme, check-ins, journal du soir, scores, photos de séance). Les photos de corps ne quittent jamais l'iPhone. Aucune mesure d'audience, aucune publicité, aucun SDK tiers, rien n'est envoyé au développeur. Détails : https://pulserecovery.app/confidentialite. Assistance : https://pulserecovery.app/support. Export et effacement complet : Profil > Mes données.

NOTIFICATIONS, SIRI ET NOTES
Toutes les notifications sont facultatives (fin de repos, score du matin, rappel de check-in, rappels de compléments, du coucher et des photos de corps). Les raccourcis Siri donnent le score, le 1RM estimé d'un exercice, les records du mois et les séances de la semaine, lancent une séance ou une course et enregistrent une prise de complément ; le score, les réponses sur l'entraînement et la prise demandent un appareil déverrouillé. Pulse demande une note au plus une fois par version, après la 5e séance ou un nouveau record, jamais pendant une séance ou une course.

L'APPAREIL DE REVUE N'A PAS DE DONNÉES DE SANTÉ, C'EST NORMAL
Le score de récupération demande plusieurs nuits de sommeil, de VFC et de FC au repos venant d'une Apple Watch ou équivalent. Sans elles, Aujourd'hui affiche un état de calibration ou de check-in (trois questions) au lieu d'un score mesuré. C'est normal, pas une erreur.

VOIR LES FONCTIONS PRINCIPALES SANS DONNÉES DE SANTÉ
1. Premier lancement : toucher « Continuer sans montre » ou autoriser Apple Santé au choix, puis remplir les courts écrans de profil et d'objectifs.
2. Séance en direct : onglet « Séance » > « Séance libre », ajouter un exercice et noter des séries. Le minuteur de repos et le récap fonctionnent sans données de santé.
3. Compléments : Profil > « Compléments » > « Ajouter un complément », puis « Pris ». Pulse ne propose jamais de dose.
4. Course : « Séance » > « Courir », autoriser la localisation, puis « Partir ». La distance demande le GPS en extérieur.
5. Export et suppression : Profil > « Mes données ».

Pulse n'est pas un dispositif médical ; l'avertissement apparaît à l'accueil et dans les Réglages.
```

## 5. Fiche

**Langue principale : français.**

### Nom

```
Pulse - Récupération & Muscu
```

28 caractères. C'est le nom publié (API de recherche d'Apple, 3 décembre 2026). Le nom affiché sous l'icône (`CFBundleDisplayName`) reste « Pulse ».

### Sous-titre (30 caractères max)

Collé avec la 1.0.6 (10), le 3 décembre 2026. Le nom, le sous-titre et les mots-clés ne changent qu'avec une nouvelle version.

```
Suivi musculation et sommeil
```

28 caractères. L'ancien sous-titre, « Récupération et musculation », répétait « récupération », déjà dans le nom : Apple n'indexe un mot qu'une fois, ces 12 caractères ne rapportaient rien. Le nouveau ajoute « suivi » et « sommeil » et garde « musculation », pour des recherches comme « suivi musculation » ou « suivi sommeil ».

Mots indexés par le nom et le sous-titre : pulse, récupération, muscu, suivi, musculation, sommeil. Ne les répète pas dans les mots-clés.

### Texte promotionnel (170 caractères max, modifiable sans nouvelle version)

```
Nouveau : fractionné guidé avec annonces vocales, kilos ou livres, et Pulse en anglais. Un score de récupération chaque matin, tes données Santé restent sur ton iPhone.
```

### Description

```
Pulse t'aide à décider comment t'entraîner aujourd'hui, à partir de ta nuit.

SCORE DE RÉCUPÉRATION
Chaque matin, Pulse lit ton sommeil, ta variabilité cardiaque (VFC) et ta fréquence cardiaque au repos dans Apple Santé, et les compare à ta propre ligne de base. Tu vois un score, ce qui l'explique, et ce qui manque quand une mesure est absente. Pas de montre ? Un check-in de trois questions prend le relais. L'écran Nuit détaille tes phases de sommeil (profond, paradoxal, léger et éveil), l'écart à ton objectif de sommeil et la régularité de ton coucher.

OBJECTIF DE SOMMEIL
Choisis ton objectif (de 6 h à 10 h) et ton heure de réveil, en semaine et le week-end. Pulse en déduit ton heure de coucher, peut te la rappeler chaque soir, et tient compte de ton objectif dans ton score.

SÉANCES DE MUSCULATION
Un programme adapté à ton niveau, ton matériel et tes douleurs ou limitations, une séance live avec chrono de repos, séries, records et récap. Pulse ajuste la séance du jour selon ta récupération, et n'augmente les charges que lorsque ta ligne de base le permet. Une charge changée en cours de séance se reporte sur les séries suivantes. Quand un exercice plafonne depuis plusieurs semaines, Pulse te le signale et te propose une variante. Tu peux aussi faire une séance libre, saisir une séance passée ou importer ton historique depuis Hevy.

PLANNING ET STATISTIQUES
Ton planning de la semaine, avec tes routines et tes jours de course, ta charge d'entraînement sur 28 jours, tes courbes de VFC et de fréquence cardiaque, tes muscles travaillés, ton assiduité et tes records. Tes courses et sorties à vélo d'Apple Santé comptent dans ta charge.

COURSE GPS
Lance ta course du jour depuis Pulse, avec son objectif ajusté à ta récupération : distance, allure et temps par kilomètre, annonces vocales à chaque kilomètre, suivi sur l'écran verrouillé, puis ton tracé, ton meilleur segment sur 5 km, 10 km et semi-marathon, et ta course comptée dans ta charge. Fractionné guidé : échauffement, efforts en temps ou en distance, récupérations et retour au calme, avec une annonce vocale à chaque bloc. Tu exportes ton tracé en GPX. Ta position ne sert qu'à la course que tu lances, et ton tracé reste sur ton iPhone, dans ton iCloud privé et dans Apple Santé.

PHOTOS DE PROGRESSION PRIVÉES
Ajoute des photos à tes séances et à tes courses : elles restent dans ton iCloud privé, avec la séance. Tes photos de corps (face, profil, dos) ne quittent jamais ton iPhone : ni iCloud, ni sauvegarde. Elles se verrouillent avec Face ID, et tu compares deux dates côte à côte ou en superposition, avec la variation de ton poids. Un rappel, toutes les deux semaines ou tous les mois, t'invite à reprendre ta photo.

PARTAGE
Partage ta séance, ta course, ta nuit ou tes records en une image prête pour une story ou une publication, ou en sticker sans fond à coller dans Instagram.

COMPLÉMENTS
Suis tes prises de vitamine D, de magnésium, de caféine et de protéines, ton stock et ta régularité, avec des rappels. Pulse ne conseille jamais de dose.

WIDGETS ET SIRI
Ton score et ta séance du jour sur l'écran d'accueil et l'écran verrouillé, et ta séance ou ta course en cours en Live Activity : tes séries s'y suivent et s'y valident. Demande ton score à Siri, démarre ta séance du jour, note ta créatine ou lance ta course d'un raccourci.

TES DONNÉES
Pas de compte, pas de serveur, pas de publicité, aucune analytics. Pulse n'écrit jamais dans iCloud les valeurs lues dans Apple Santé : elles restent sur ton iPhone (et dans sa sauvegarde, si tu l'as activée). Ce que tu saisis et ce que Pulse calcule se synchronise dans ton iCloud privé, auquel personne d'autre n'a accès. Tes photos de corps restent seulement sur ton iPhone. Tu exportes tout en JSON ou CSV, ou tu supprimes tout, depuis l'app.

Pulse n'est pas un dispositif médical. Le score et les ajustements sont des repères d'entraînement, pas un avis médical.
```

Points à contrôler avant de coller : chaque fonction citée existe dans le build soumis (widgets, écran verrouillé, Live Activity, import Hevy, rappels de compléments, course GPS et export GPX, photos de séance et photos de corps, objectif de sommeil et rappel de coucher, partage, plateau, raccourcis Siri). Le meilleur segment des records de course est calculé pour les courses suivies dans Pulse et pour celles d'Apple Santé qui ont des échantillons de distance ou un tracé (#88) ; une course sans l'un ni l'autre garde l'allure moyenne.

### Nouveautés de la version 1.0.5

Le texte collé dans App Store Connect avec le build 1.0.5 (12), soumis à la revue le 30 novembre 2026.

```
Nouveautés de la 1.0.5

• Journal du soir : note ta soirée en quelques tags, retrouve chaque journée dans le Carnet, et vois ce qui pèse vraiment sur ta récupération.
• Objectif de sommeil : choisis ton objectif et ton heure de réveil. Pulse en déduit ton heure de coucher, peut te la rappeler chaque soir, et en tient compte dans ton score.
• Progression plus fine : après une hausse de charge, Pulse garde des répétitions équivalentes, accélère quand l'effort était facile (RPE 7 ou moins), allège après plus de 4 semaines d'arrêt et te propose de repartir un peu plus léger sur un plateau.
• Objectifs : une cible sur chaque série qui atteint l'objectif du jour, et « Objectifs atteints » dans le récap et l'historique.
• Records : ta meilleure charge à 1, 3, 5, 8, 10 et 12 répétitions, et tes records récents avec le gain.
• Fiche exercice : la tendance de ton 1RM projetée sur 12 semaines et un objectif à long terme daté.
• Barres olympique, femme, EZ et trap bar dans le calculateur de disques. RPE et progression se coupent exercice par exercice.
• Statistiques : nouvel onglet Séances avec tes zones de répétitions, ton RPE moyen et tes routines les plus faites.
• Partage rapide : ta séance, ta course, ta nuit ou tes records en image pour une story, ou en sticker sans fond.
• Raccourcis Siri : demande ton score, ton 1RM, tes records du mois ou tes séances de la semaine, démarre ta séance, note ta créatine ou lance ta course.
• Course : exporte ton tracé en GPX, et tes records gardent ton meilleur segment sur 5 km, 10 km et semi-marathon.
• Séance : une durée se saisit comme un minuteur (1:30), une charge changée se reporte sur les séries suivantes, et la Live Activity permet de valider ta série.
• Photos de corps : un rappel toutes les deux semaines ou tous les mois.
• Statistiques plus précises au toucher, calendrier cliquable, et de nombreuses corrections.
```

### Nouveautés de la version 1.0.4 (pour mémoire)

Ce qui accompagnait le build 1.0.4 (3) du 24 novembre (PR #35 à #41).

```
Nouveautés de la 1.0.4

• Séance en direct repensée : la série à faire est mise en avant, chaque exercice a son anneau de progression, et la validation vibre et s'anime.
• Balaye une série vers la droite pour la valider, vers la gauche pour la supprimer.
• La Live Activity suit tes séries dans la Dynamic Island et sur l'écran verrouillé (4/15).
• Corrections d'affichage des statistiques et de l'écran Nuit.
```

### Captures d'écran à reprendre

Les captures de la fiche datent de la 1.0.3 (thème argentique, 22 et 23 novembre ; ce sont aussi celles du site, `site/public/screens/`). Celles-ci ne montrent plus l'interface actuelle, à reprendre sur l'iPhone :

- **Séance en direct** : refonte de la 1.0.4 (anneaux de progression, barre de segments, série à faire éclairée).
- **Détail ou récap de séance** : bouton Partager dans la barre d'outils (1.0.4), carte « Plateau possible » dans le récap (1.0.5). `workout.jpg` du site n'a pas le bouton Partager.
- **Nuit** : l'écart à l'objectif et la régularité du coucher (1.0.5).
- **Planning** : jours de course dans la semaine et calendrier cliquable ; l'éditeur de programme a « Ajouter une course ».
- **Live Activity et Dynamic Island** : anneau des séries « 4/15 » et bouton « Valider ».
- **Aujourd'hui** : la bannière du check-in propose « Connecter Apple Santé » ; à reprendre seulement si la capture montre l'état sans montre.
- **Profil › Paramètres** : section Sommeil, Diagnostic dans À propos, « Noter Pulse ».
- **Séance en direct, objectifs** : la cible en coin du numéro d'une série qui atteint l'objectif du jour (1.0.5).
- **Stats › Records** : la carte « Records récents », avec ses gains et ses pastilles (1.0.5).
- **Stats › Séances** : le nouvel onglet, avec le RPE moyen, la durée moyenne, les objectifs atteints et les zones de répétitions (1.0.5).
- **Fiche exercice › Progression** : la tendance du 1RM prolongée en pointillés et l'objectif à long terme daté (1.0.5).
- **Calculateur de disques** : les barres olympique, femme, EZ et trap bar en puces (1.0.5).
- **Journal du soir** : la feuille de tags du soir (1.0.5).
- **Carnet** : une journée du Carnet avec son journal (1.0.5).

À ajouter si la place le permet : une capture du partage (feuille de partage avec l'aperçu de la story).

### Mots-clés (100 caractères max, séparés par des virgules, sans espace)

Collés avec la 1.0.6 (10), le 3 décembre 2026, en même temps que le nouveau sous-titre :

```
VFC,HRV,sport,salle,gym,carnet,programme,entraînement,séance,coach,montre,cardio,watch,poids
```

92 caractères (94 octets : le compteur d'App Store Connect peut compter les lettres accentuées double, il reste de la marge dans les deux cas).

Pourquoi ces mots :
- **Sortis** : « sommeil » (maintenant dans le sous-titre), « muscu » (déjà dans le nom), et des mots que presque personne ne tape : « coucher », « score », « charge », « compléments », « GPX ». « course » est sorti aussi : la recherche est trustée par les grosses apps de running, une app récente n'y apparaît pas.
- **Entrés** : ce qu'on tape pour trouver une app de salle. Apple combine les mots du nom, du sous-titre et des mots-clés, et ignore les petits mots : « salle » + « sport » répond à « salle de sport », « carnet » + « entraînement » à « carnet d'entraînement », « programme » + « musculation » à « programme musculation », « coach », « montre » et « watch » aux recherches d'apps pour la montre, « cardio » aux recherches de fréquence cardiaque.
- Pas de nom de concurrent ni de marque d'Apple (« Whoop », « Apple Watch ») : la revue le refuse.

Ancienne liste, collée pour la 1.0.5 (12) le 30 novembre 2026 : `VFC,HRV,sommeil,coucher,score,entraînement,séance,compléments,charge,programme,muscu,course,GPX`.

Les mots déjà présents dans le nom, le sous-titre ou la catégorie (« récupération », « musculation », « forme ») ne sont pas répétés : Apple les indexe déjà.

Ce qui en a décidé : les statistiques d'App Store Connect au 1er décembre 2026 donnent 146 impressions, 11 vues de la fiche et 4 téléchargements. Une fois ouverte, la fiche convertit bien (4 téléchargements pour 11 vues) ; le blocage est que l'app apparaît trop peu dans les recherches. Les mots-clés, le sous-titre et la fiche English (U.K.) (§5 ter) servent à faire monter les impressions. Après la 1.0.6, compare les impressions issues de la recherche (Acquisition › Sources) sur deux à trois semaines avant de changer à nouveau.

### Catégories

- Principale : **Forme et santé** (Health & Fitness).
- Secondaire : laisse vide, ou « Style de vie » si tu veux une seconde catégorie.

### URL

| Champ | Valeur |
| :--- | :--- |
| URL d'assistance | `https://pulserecovery.app/support` |
| URL de la politique de confidentialité | `https://pulserecovery.app/confidentialite` |
| URL marketing | facultative, laisse vide |

Vérifié le 28 novembre 2026 : les deux adresses répondent (HTTP 200) après redirection vers `https://d-seonay.github.io/pulse/confidentialite/` et `https://d-seonay.github.io/pulse/support/`, et ce sont celles de `PulsePrivacyPolicyURL` (`Pulse/Info.plist`) et de l'app (lien « Politique de confidentialité » de Mes données).

Le 30 novembre 2026, l'URL d'assistance saisie dans App Store Connect était encore `https://d-seonay.github.io/kairos/support/`, une page 404. Elle a été corrigée ce jour-là en `https://pulserecovery.app/support`, avant la soumission de la 1.0.5 (12).

Contact de la revue : le contact public est la page des issues du dépôt, `https://github.com/D-Seonay/pulse/issues`. App Store Connect demande un nom, un téléphone et un e-mail pour la revue elle-même (non publiés sur la fiche) : ce sont les tiens, ils ne sont pas dans ce dépôt.

## 5 bis. Fiche en anglais (English (U.S.))

À ajouter dans App Store Connect comme localisation « English (U.S.) » de la fiche (#95), à partir de la 1.0.6. Les réponses de
confidentialité (§1), de classification (§2) et de chiffrement (§3) ne dépendent pas de la langue : rien à refaire. Les notes
pour la revue sont déjà en anglais (§4).

**Langue principale de la fiche.** Depuis la 1.0.6, un iPhone dans une autre langue que le français ou l'anglais (allemand,
espagnol…) affiche l'app en anglais. L'App Store, lui, montre la fiche de la langue principale dans un pays dont la langue n'a
pas de fiche. Pour que la fiche suive l'app, passer la langue principale à « English (U.S.) » (Informations sur l'app ›
Langue principale) et garder le français comme localisation. Tant qu'elle reste le français, un Allemand voit la fiche en
français et l'app en anglais.

À savoir avant de coller :
- **Politique de confidentialité et assistance** : depuis le 6 décembre 2026 (#194), les deux pages existent en anglais,
  `https://pulserecovery.app/en/privacy` et `https://pulserecovery.app/en/support` (pages statiques `docs/confidentialite/en/`
  et `docs/support/en/`). Les fiches anglaises pointent encore sur `/confidentialite` et `/support`, dont l'en-tête propose
  la version anglaise ; les deux adresses anglaises peuvent les remplacer dans App Store Connect (URL d'assistance et URL de
  confidentialité des fiches English (U.S.) et English (U.K.)).
- **Captures d'écran** : à prendre avec l'iPhone en anglais (Réglages › Général › Langue et région), mêmes écrans que la fiche
  française (§5, « Captures d'écran à reprendre »).
- **Unités** : la fiche anglaise parle de livres et de miles ; ils viennent de #132 (unités), livré avec la 1.0.6.

### Name

| Choice | Text | Characters (30 max) |
| :--- | :--- | :--- |
| 1 (preferred) | Pulse | 5 |
| 2 | Pulse - Recovery & Training | 27 (refusé : déjà pris par une autre app) |
| 3 (publié) | Pulse - Recovery & Strength | 27 |

### Subtitle (30 characters max)

```
Gym log, sleep & HRV score
```

26 caractères. Le nom anglais publié, « Pulse - Recovery & Strength » (« Recovery & Training » était pris), contient déjà « recovery » et « strength » : l'ancien sous-titre, « Recovery & strength training », les répétait. Celui-ci ajoute gym, log, sleep, HRV et score.

### Promotional text (170 characters max)

```
Now in English. A recovery score every morning, workouts adjusted to your night, guided intervals and GPS runs, with your Apple Health data kept on your iPhone.
```

160 caractères.

### Description (4,000 characters max)

```
Pulse helps you decide how to train today, based on last night.

RECOVERY SCORE
Every morning, Pulse reads your sleep, heart rate variability (HRV) and resting heart rate from Apple Health, and compares them with your own baseline. You see a score, what explains it, and what's missing when a measurement is absent. No watch? A three-question check-in takes over. The Night screen breaks down your sleep stages (deep, REM, core and awake), the gap to your sleep goal and how regular your bedtime is.

SLEEP GOAL
Pick your goal (6 to 10 hours) and your wake-up time, on weekdays and weekends. Pulse works out your bedtime, can remind you every evening, and takes your goal into account in your score.

STRENGTH WORKOUTS
A program fitted to your level, your equipment and your pain or limitations, plus a live workout with a rest timer, sets, PRs and a recap. Pulse adjusts today's workout to your recovery, and only raises the weights when your baseline allows it. A weight changed mid-workout carries over to the next sets. When an exercise has stalled for several weeks, Pulse tells you and suggests a variation. You can also do a free workout, log a past workout or import your history from Hevy.

PLANNING AND STATS
Your weekly plan with your routines and run days, your training load over 28 days, your HRV and heart rate trends, the muscles you worked, your consistency and your PRs. Runs and rides from Apple Health count toward your load.

GPS RUNS
Start today's run from Pulse, with its goal adjusted to your recovery: distance, pace and splits, voice announcements along the way, lock screen tracking, then your route, your best 5K, 10K and half-marathon segments, and your run counted in your load. Guided intervals: warm-up, efforts by time or distance, recoveries and cool-down, with a voice cue at each block. Export your route as GPX. Your location is only used for the run you start, and your route stays on your iPhone, in your private iCloud and in Apple Health.

PRIVATE PROGRESS PHOTOS
Add photos to your workouts and runs: they stay in your private iCloud, with the workout. Your body photos (front, side, back) never leave your iPhone: no iCloud, no backup. They lock with Face ID, and you compare two dates side by side or overlaid, with your weight change. A reminder every two weeks or every month prompts you to take a new one.

SHARING
Share your workout, run, night or PRs as an image ready for a story or a post, or as a transparent sticker to paste into Instagram.

SUPPLEMENTS
Track your vitamin D, magnesium, caffeine and protein, your stock and your consistency, with reminders. Pulse never recommends a dose.

WIDGETS AND SIRI
Your score and today's workout on the Home Screen and Lock Screen, and your ongoing workout or run as a Live Activity: follow and check off your sets right there. Ask Siri for your score, start today's workout, log your creatine or start a run with a shortcut.

YOUR UNITS, YOUR LANGUAGE
Pulse is available in English and French. Weights in kilograms or pounds, distances in kilometers or miles depending on your region.

YOUR DATA
No account, no server, no ads, no analytics. Pulse never writes the values it reads from Apple Health to iCloud: they stay on your iPhone (and in its backup, if you turned it on). What you enter and what Pulse calculates syncs to your private iCloud, which no one else can access. Your body photos stay on your iPhone only. Export everything as JSON or CSV, or delete everything, right from the app.

Pulse is not a medical device. The score and adjustments are training guidance, not medical advice.
```

3592 caractères. Mêmes points à contrôler que la description française.

### Keywords (100 characters max, comma-separated, no spaces)

```
readiness,workout,lifting,weight,tracker,planner,program,coach,watch,bodybuilding,training,split
```

96 caractères, collés le 3 décembre 2026. « pulse », « recovery » et « strength » sont dans le nom, « gym », « log », « sleep », « HRV » et « score » dans
le sous-titre, et « fitness » dans la catégorie : Apple les indexe déjà. Les mots se combinent : « workout » + « tracker »,
« log » ou « planner », « weight » + « lifting », « workout » + « split ».
Sortis par rapport au premier jet : bedtime, supplements, load, running, GPX, pounds, peu tapés ou trustés par les grosses apps.

### What's New in 1.0.6

Collé avec la 1.0.6 (10) le 3 décembre 2026, dans les fiches English (U.S.) et English (U.K.).

```
What's new in 1.0.6

• Pulse now speaks English: the whole app, Siri, widgets, voice announcements and the exercise library. The Language row in Settings opens the iOS language choice.
• Guided intervals: describe your intervals in the routine (warm-up, efforts by time or distance, recoveries, cool-down). During the run, a voice announces each block, and the screen and Live Activity show what's left.
• Pounds or kilograms: choose your weight unit in Settings. Distances and paces follow your region, in kilometers or miles.
• Missed yesterday's workout? Today asks whether to do it now or keep today's workout.
• No watch? "I don't have a watch" hides the check-in banner.
• Your long-term goal shows during the workout, and RPE disappears from exercises where you turned it off.
• Tips reveal the hidden gestures, once each.
• Every exercise has an icon that matches its movement.
• Clearer Today, Planning, Profile and workout detail screens, and many fixes.
```

### Nouveautés de la version 1.0.6 (fiche française)

Collé avec la 1.0.6 (10) le 3 décembre 2026.

```
Nouveautés de la 1.0.6

• Fractionné guidé : décris ton fractionné dans la routine (échauffement, efforts en temps ou en distance, récupérations, retour au calme). Pendant la course, une voix annonce chaque bloc, l'écran et la Live Activity montrent ce qu'il reste.
• Livres ou kilos : choisis ton unité de poids dans les paramètres. Les distances et les allures suivent ta région, en kilomètres ou en miles.
• Pulse existe maintenant en anglais. La ligne « Langue » des paramètres ouvre le choix de langue d'iOS.
• Séance d'hier manquée ? L'accueil te propose de la faire aujourd'hui ou de garder ta séance du jour.
• Pas de montre ? « Je n'ai pas de montre » masque la bannière du check-in.
• Ton objectif à long terme s'affiche pendant la séance, et le RPE disparaît des exercices où tu l'as coupé.
• Des astuces te font découvrir les gestes cachés, une seule fois chacune.
• Chaque exercice a une icône qui suit son mouvement.
• Accueil, planning, profil et détail de séance plus clairs, et de nombreuses corrections.
```

## 5 ter. Fiche English (U.K.), pour la recherche en France

Sur l'App Store français, Apple indexe deux localisations : le français et l'English (U.K.). Une fiche English (U.K.) donne
donc 100 caractères de mots-clés de plus en France. Elle est aussi celle que voient les Britanniques : son texte doit rester
un vrai texte anglais.

Ajoutée dans App Store Connect avec la 1.0.6, le 3 décembre 2026 :
- **Nom** : `Pulse - Recovery & Gym Log` (26). App Store Connect refuse de réutiliser le nom de la fiche U.S. pour la fiche U.K.
- **Sous-titre** : `Strength, sleep & HRV score` (27), pour ne pas répéter les mots du nom.
- **Texte promotionnel, description, nouveautés, URL d'assistance, captures** : les mêmes que la fiche English (U.S.) (§5 bis).
- **URL de confidentialité** (App Privacy, par langue) : `https://pulserecovery.app/confidentialite`, à saisir pour chaque langue ajoutée, sinon la soumission est bloquée.
- **Mots-clés** : un mélange. Les mots anglais servent au Royaume-Uni, les mots français (sans doublon avec §5) aux
  recherches en France.

```
readiness,workout,lifting,tracker,program,coach,watch,récup,compléments,créatine,haltères
```

89 caractères (93 octets). « compléments » revient ici : peu tapé, mais une app récente peut s'y placer et la place ne
manque plus. « récup » répond aux recherches abrégées, que « récupération » (dans le nom) ne couvre pas toujours.

Source sur l'indexation par pays : la table « App Store localizations » de l'aide App Store Connect
(https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations), qui associe
l'English (U.K.) à la France. Les tests publiés par des outils d'ASO (AppTweak, Appfigures) vont dans le même sens. Apple peut
changer cette règle : vérifie la table avant de coller.

## 5 quater. Apple Watch (V2c) — à coller quand la version avec la montre part

À ajouter à la version qui livre l'app Apple Watch (pas à la 1.0.6 déjà soumise). Rien des sections précédentes n'est réécrit : ce bloc s'y ajoute. Chaque phrase décrit ce que fait le code de la branche `v2c-apple-watch` ; relis-la contre le build envoyé.

### Données non collectées : toujours vrai

La réponse du §1 ne change pas. L'app montre n'a aucun serveur ni SDK. Elle lit la fréquence cardiaque, écrit des entraînements avec leur énergie active dans Apple Santé, et échange l'état de la séance avec l'iPhone directement (WatchConnectivity, d'appareil à appareil). Rien ne part chez le développeur ni chez un tiers. `PulseWatch/PrivacyInfo.xcprivacy` : aucun suivi, aucune donnée collectée ; API `UserDefaults` avec la seule raison `CA92.1` : l'app montre y garde, dans `UserDefaults.standard`, les identifiants des entraînements que l'iPhone lui a demandé de supprimer, tant que HealthKit ne l'a pas fait (montre verrouillée). La FC mesurée ne va jamais dans iCloud ; l'iPhone n'en garde que la moyenne et le maximum en mémoire pour le récap. La politique de confidentialité a un paragraphe « Ton Apple Watch » (`docs/confidentialite/index.html`) : la page est en ligne dès la fusion, donc à fusionner avec cette version.

### Description : paragraphe à ajouter (français)

À placer après « SÉANCES DE MUSCULATION » dans la description française (§5).

```
APPLE WATCH
Pendant une séance démarrée sur l'iPhone, ta montre affiche la série à faire et le repos. Tourne la couronne pour régler la charge ou les répétitions, touche « Valider » : la série est notée sur l'iPhone. À la fin du repos, la montre vibre, poignet baissé. Ta montre mesure ta fréquence cardiaque ; Pulse enregistre un seul entraînement dans Apple Santé, avec l'énergie dépensée, la fréquence cardiaque mesurée y étant rattachée. Sans montre, rien ne change.
```

### Description : paragraphe à ajouter (English, U.S. et U.K.)

À placer après « STRENGTH WORKOUTS » dans la description anglaise (§5 bis ; la fiche English (U.K.) reprend le même texte).

```
APPLE WATCH
During a workout you started on your iPhone, your watch shows the set to do and the rest timer. Turn the Digital Crown to adjust the weight or reps, tap "Validate": the set is logged on your iPhone. The watch taps your wrist when the rest ends, even with your wrist down. Your watch measures your heart rate; Pulse saves a single workout to Apple Health, with the energy burned and the measured heart rate attached to it. No watch? Nothing changes.
```

« Validate » est le libellé anglais du bouton de la montre (catalogue de `PulseWatchLink`). La description reste sous 4 000 caractères (le bloc ajoute environ 400 caractères).

### Notes pour la revue : bloc à ajouter

À coller à la suite des notes du §4 (anglais, puis français pour mémoire). Les notes du §4 font 3 402 caractères pour 4 000 permis : ce bloc fait environ 1 000 caractères en anglais. Si le total dépasse 4 000, raccourcir la ligne « RUN AND SIRI » du §4 plutôt que ce bloc.

```
APPLE WATCH APP (optional, the app is fully usable without a watch)
The watch app follows a workout started on the iPhone: it shows the current set and the rest timer, and validates sets. It cannot start or finish a workout, and has no standalone mode. During a workout the watch measures heart rate; the app reads it to display it, and saves one strength workout to Apple Health with the active energy burned, the measured heart rate being attached to it. The "workout-processing" background mode (watch app only, never in the iPhone app) keeps the app alive with the wrist down. Nothing leaves the user's devices: iPhone and watch talk directly over WatchConnectivity.
HOW TO TEST WITHOUT A WATCH: nothing to do. The iPhone app behaves the same when no watch is paired, and Settings has no "Apple Watch" section.
HOW TO TEST WITH A WATCH: pair an Apple Watch (watchOS 26), install Pulse from the Watch app if needed. On the iPhone, "Séance" tab > "Séance libre", add an exercise, start. The watch opens Pulse and shows the set (open it by hand if not). Turn the Crown, tap "Valider" ("Validate" on an English watch): the set is checked on the iPhone and the watch shows the rest. Allow Health on the watch at first launch.
```

```
APP APPLE WATCH (facultative, l'app marche entièrement sans montre)
L'app montre suit une séance démarrée sur l'iPhone : elle affiche la série en cours et le repos, et valide les séries. Elle ne démarre ni ne termine une séance, et n'a pas de mode autonome. Pendant la séance, la montre mesure la fréquence cardiaque ; l'app la lit pour l'afficher et enregistre un entraînement de musculation dans Apple Santé, avec l'énergie active dépensée, la FC mesurée y étant rattachée. Le mode d'arrière-plan « workout-processing » (app montre seulement, jamais l'app iPhone) la garde vivante poignet baissé. Rien ne quitte les appareils de l'utilisateur : l'iPhone et la montre se parlent directement par WatchConnectivity.
POUR TESTER SANS MONTRE : rien à faire. L'app iPhone se comporte pareil sans montre jumelée, et les Réglages n'ont pas de section « Apple Watch ».
POUR TESTER AVEC UNE MONTRE : jumeler une Apple Watch (watchOS 26), installer Pulse depuis l'app Watch si besoin. Sur l'iPhone, onglet « Séance » > « Séance libre », ajouter un exercice, démarrer. La montre ouvre Pulse et affiche la série (l'ouvrir à la main sinon). Tourner la couronne, toucher « Valider » : la série est cochée sur l'iPhone et la montre affiche le repos. Autoriser Santé sur la montre au premier lancement.
```

Le relecteur n'a en général pas de montre : le texte l'écrit en tête pour qu'il n'en cherche pas. Les captures montre (ci-dessous) montrent ce qu'il ne verra pas.

### Captures Apple Watch à fournir

App Store Connect demande des captures Apple Watch pour une app qui a une app watchOS. Prends-les depuis les simulateurs jumelés (`docs/app-store/verification-apple-watch.md`, partie 1), avec la montre en français, puis en anglais pour les fiches English.

- **Tailles** : vérifie la liste dans App Store Connect (Captures d'écran, Apple Watch) au moment de les charger. À la date de ce document, une taille suffit pour toutes les montres : Apple Watch Ultra 3 en 422 × 514 px, ou Series 11 en 416 × 496 px (autres formats acceptés : Ultra 2, 410 × 502 px ; Series 9, 396 × 484 px). De 1 à 10 captures, en PNG ou JPEG sans transparence.
- **Écrans à montrer** (3 à 5, dans cet ordre) :
  1. la série à faire (« Série 2 sur 4 », charge et répétitions, « Valider ») ;
  2. la valeur sélectionnée à la couronne (cadre visible) ;
  3. le repos (anneau et temps restant, « Ensuite ») ;
  4. l'écran d'attente (« Aucune séance en cours », « Démarre ta séance sur l'iPhone ») ;
  5. facultatif : « Toutes les séries sont faites ».
- **Ce qu'elles ne doivent pas montrer** : une FC inventée ou un chiffre qui ne vient pas d'une séance simulée. Le mode de démonstration (`-PulseWatchDemo`) affiche 128 bpm : c'est acceptable pour une capture, tant que la fiche ne promet rien de plus.

## 6. Avant de soumettre

À cocher par Mathéo (spec M8 §10).

- [ ] La branche `m8-confidentialite` est fusionnée dans `master`.
- [ ] GitHub Pages est activé : dépôt, Settings, Pages, source `master`, dossier `/docs`.
- [ ] `https://pulserecovery.app/confidentialite` et `https://pulserecovery.app/support` répondent, sans erreur 404, et le lien « Politique de confidentialité » de Profil, Mes données ouvre bien la première.
- [ ] Un build contenant M8a (manifestes de confidentialité, déplacement des données Apple Santé) est installé sur l'iPhone, et l'historique (scores, courses, pesées) est intact après la mise à jour.
- [ ] Le test de restauration est fait : désinstaller, réinstaller, retrouver séances, compléments, programme et scores depuis iCloud. Les courses et le poids reviennent par une nouvelle lecture d'Apple Santé ; le détail brut des nuits passées ne revient pas (attendu).
- [ ] 14 jours d'usage sans perte de donnée ni plantage.
- [ ] M8b (accessibilité) fusionnée, `AccessibilityAuditUITests` lancé sur l'iPhone et la liste de vérification VoiceOver passée (`docs/app-store/verification-accessibilite.md`, ajouté par M8b).
- [ ] App Store Connect : « Données non collectées » (§1), questionnaire de classification (§2), chiffrement exempt (§3), notes pour la revue (§4), textes et URL de la fiche (§5).
- [ ] Les captures d'écran sont prises (iPhone) et chargées.
- [ ] Statut d'opérateur DSA renseigné si l'app est proposée dans l'Union européenne.
- [ ] Tarif et pays de disponibilité choisis.
- [ ] Schéma CloudKit déployé en production. Le 30 novembre 2026, la console de `iCloud.fr.seonay.pulse` ne montre que le type `Users`, en développement comme en production. Sans ce déploiement, la synchro iCloud ne marche pas pour les builds TestFlight et App Store. Un simple build Debug ne suffit pas : il ne crée en développement que les types et les champs qui ont déjà reçu une valeur sur l'iPhone, et les autres manqueraient en production. Dans l'ordre :
  1. Lancer un build **Debug** depuis Xcode sur l'iPhone (un build TestFlight synchronise avec la production, où le schéma ne se crée pas).
  2. Profil › Mes données › Outils de développement › Données (debug) › « Créer le schéma CloudKit (développement) ». Attendre « Schéma CloudKit créé en développement : 18 types. ». Une erreur s'affiche dans la section Stockage du même écran.
  3. CloudKit Console › `iCloud.fr.seonay.pulse` › environnement **Development** › Schema › Record Types : vérifier les 18 types et leurs champs (`CD_` + nom de la propriété, par exemple `CD_rpeEnabled`, `CD_goalWeightKg`, `CD_goalReps` et `CD_goalSetAt` sur `CD_StoredExerciseSettings`) :
     `CD_StoredProfile`, `CD_StoredProgram`, `CD_StoredRoutineDay`, `CD_StoredRoutineExercise`, `CD_StoredUserExercise`, `CD_StoredWorkoutSession`, `CD_StoredWorkoutSet`, `CD_StoredScheduledDay`, `CD_StoredDailyRecovery`, `CD_StoredCheckIn`, `CD_StoredSupplement`, `CD_StoredSupplementIntake`, `CD_StoredBodyMeasurement`, `CD_StoredPersonalRecord`, `CD_StoredExerciseSettings`, `CD_StoredRunTrack`, `CD_StoredSessionPhoto`, `CD_StoredJournalEntry`. Ce sont les modèles synchronisés de `PersistenceStack.syncedModels` ; les données locales (caches Apple Santé, séance en cours, brouillons de course) n'y sont pas, c'est normal.
  4. « Deploy Schema Changes… » vers la production, puis vérifier les mêmes types dans l'environnement **Production**.
  5. Attention : ce déploiement est définitif. Un type ou un champ déployé en production ne peut plus être supprimé ; une prochaine version du schéma (le fractionné, #94) ne pourra qu'en ajouter. Refaire les étapes 1 à 4 après chaque changement de schéma.
- [ ] Un build TestFlight récent est sélectionné pour la soumission, puis soumission à la revue.
- [ ] Si la revue rejette l'app faute de données de santé de test : plan B, un mode démo (hors périmètre de M8).
