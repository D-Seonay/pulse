# Pulse — fiche App Store Connect

Text to copy into App Store Connect. App version: 1.0.8 (App Store Connect assigns the build number at upload; build submitted: 1.0.8 (20), see §5 septies). History: 1.0.7 (38) submitted for review on 16 December 2026; 1.0.6 (10) on 3 December 2026; 1.0.3 (3) and 1.0.4 (3) on 24 November 2026. Promotional texts and descriptions (§5, §5 bis) were read against the code on 10 December 2026, `master` at `81d595c5`, and their data paragraphs were updated on 22 December 2026 for the usage statistics; previous full read-through: 28 November 2026, `master` at `98ce71c` (up to pull request #114).

Si le code change (nouveau service, nouvelle donnée envoyée hors de l'iPhone, nouvelle analytics), reprends ce document et la politique de confidentialité avant de soumettre : chaque phrase doit rester vraie pour le build envoyé.

## 1. Confidentialité de l'app

**Réponse à donner, dès la version qui embarque les statistiques d'usage anonymes (PR « iOS usage analytics », `docs/analytics.md`) : « Données collectées »**, avec seulement ces deux types :

| Type de données (App Store Connect) | Usage | Lié à l'identité de l'utilisateur | Utilisé pour le suivi |
| :--- | :--- | :--- | :--- |
| Données d'utilisation › Interactions avec le produit (Usage Data › Product Interaction) | Analyse (Analytics) | Non | Non |
| Localisation › Localisation approximative (Location › Coarse Location) | Analyse (Analytics) | Non | Non |

Rien d'autre : ni Santé et forme, ni Identifiants, ni Diagnostics, ni Contenu de l'utilisateur, ni Coordonnées. Les builds publiés avant cette version n'envoient rien : pour eux, « Données non collectées » était la bonne réponse.

Justification : Pulse envoie des statistiques d'usage anonymes (écran ouvert, fonction utilisée, quelques propriétés grossières par tranche) au serveur Umami du développeur, hébergé par lui en France (`https://stats.seonay.eu`), sans aucun identifiant (ni IDFA, ni IDFV, ni identifiant d'installation), sans aucune donnée lue dans Apple Santé ou calculée à partir d'elle, sans texte libre. Elles sont **non liées** à l'utilisateur (aucun identifiant, Umami ne garde pas l'adresse IP et son empreinte de session change chaque mois) et **non utilisées pour le suivi** (aucun croisement avec d'autres apps, sites ou courtiers en données) : pas d'App Tracking Transparency, pas de `NSUserTrackingUsageDescription`. Umami déduit de l'adresse IP le pays, la région et la ville de chaque session : d'où la localisation approximative, déclarée par prudence. Conservation 25 mois, puis effacement automatique. Réglage « Partager des statistiques d'usage anonymes » (Profil › Paramètres › À propos), actif par défaut (mesure d'audience exemptée de consentement), qui coupe tout envoi dès l'action suivante. Aucun SDK d'analyse ou de publicité tiers n'est embarqué. Pulse n'écrit jamais dans iCloud les valeurs lues dans Apple Santé : elles restent dans un magasin local de l'iPhone, et ce que l'utilisateur saisit ou ce que Pulse calcule ne se synchronise que dans le CloudKit privé de l'utilisateur, que le développeur ne peut pas lire.

La position sert seulement pour une course que l'utilisateur lance : sur l'écran de départ, app ouverte, pour vérifier le signal GPS avant de partir, puis pendant la course. La distance et le tracé simplifié restent sur l'iPhone, dans son iCloud privé et dans Apple Santé. Ils ne sont envoyés ni au développeur ni à un tiers : ces données ne sont pas collectées au sens d'App Store Connect.

Les photos de séance sont du contenu créé par l'utilisateur : elles se synchronisent dans son iCloud privé avec la séance et font partie de son export CSV. Les photos de corps ne quittent jamais l'iPhone : ni iCloud, ni sauvegarde, ni export général ; seul l'utilisateur peut les exporter, vers Fichiers. Aucune image n'est envoyée au développeur ni à un tiers, et les métadonnées (dont la position) sont retirées de chaque image : ces données ne sont pas collectées au sens d'App Store Connect.

L'export GPX d'une course (1.0.5) est un fichier que l'utilisateur crée et partage lui-même par la feuille de partage : il contient la position GPS de la course, Pulse ne l'envoie nulle part et l'efface quand on quitte le détail de la course. Les raccourcis Siri (App Intents) s'exécutent sur l'iPhone, sans serveur de Pulse. La demande de note (`requestReview` de StoreKit) est affichée par iOS ; Pulse n'en reçoit rien. Rien de cela n'est collecté.

Les rapports de plantage et de lenteur de MetricKit (livrés par iOS au lancement qui suit le problème) restent sur l'iPhone, hors sauvegarde, sans le texte libre des exceptions (`composedMessage`, `arguments`), dans Profil > Paramètres > À propos > Diagnostic. Pulse ne les envoie jamais : l'utilisateur peut en partager un lui-même, par la feuille de partage (un mail à l'assistance, par exemple). Cet envoi facultatif, ponctuel et fait par l'utilisateur entre dans les cas de divulgation facultative d'Apple : ces données ne sont pas collectées au sens d'App Store Connect.

À coller si le champ « Notes » existe : *Pulse sends only anonymous usage statistics (screens opened and features used, bucketed counts, no identifier, no health data, no free text) to the developer's own Umami server in France; they are not linked to the user, not used for tracking, kept 25 months, and can be turned off in Settings > About. There is no third-party analytics or advertising SDK. Pulse never writes Apple Health values to iCloud: they stay in an on-device store that is never synced. User-entered data and scores computed by Pulse sync only to the user's own private iCloud (CloudKit private database), which the developer cannot access. Location is used only for a run the user starts: on the run's start screen, in the foreground, to check the GPS signal before the run, then during the run. The run's distance and simplified route stay on the iPhone, in the user's private iCloud and in Apple Health, and are never sent to the developer or a third party. Profile values proposed from Apple Health during onboarding (sex, birth date, height, weight) are saved only once the user validates them in the profile form, as user-entered data. Session photos sync only to the user's private iCloud with their workout and are part of the user's own CSV export. Body photos never leave the iPhone (no iCloud, no device backup, not in the app's general export); only the user can export them, to the Files app. No image is ever sent to the developer or a third party, and metadata such as location is removed from every image.*

Cohérence avec le build :
- `Pulse/PrivacyInfo.xcprivacy` et celui de l'extension widgets : `NSPrivacyTracking` faux, aucun domaine de suivi, API `UserDefaults` avec deux raisons. `NSPrivacyCollectedDataTypes` : vide pour l'extension widgets (aucune statistique n'en part) ; dans celui de l'app, `NSPrivacyCollectedDataTypeProductInteraction` et `NSPrivacyCollectedDataTypeCoarseLocation`, non liés, sans suivi, usage `NSPrivacyCollectedDataTypePurposeAnalytics`, comme les réponses ci-dessus. Le réglage des statistiques vit dans sa propre suite (`fr.seonay.pulse.analytics`), couverte par `CA92.1`. `CA92.1` : les réglages locaux de l'app sont dans `UserDefaults.standard` (le coucher déduit des nuits, le rappel de photo ou la demande de note de la 1.0.5, par exemple ; les autres suites nommées ne servent qu'aux tests d'interface en debug). `1C8F.1` : l'app et l'extension des widgets ouvrent les préférences du groupe d'apps `group.fr.seonay.pulse` (`WidgetThemeStore` et `WidgetUnitsStore`, pour le thème et l'unité de poids des widgets et des Live Activities) ; les widgets lisent aussi un fichier de ce groupe. `make lint` vérifie ces deux raisons dans les deux manifestes (`scripts/check-privacy-manifests.sh`).
- `Pulse/Pulse.entitlements` porte `aps-environment` (capacité Push Notifications) : CloudKit s'en sert pour ses notifications silencieuses, qui importent les écritures d'un autre appareil sans rouvrir l'app (mode d'arrière-plan `remote-notification`). Pulse n'envoie aucune notification push lui-même et n'a pas de serveur de notifications : rien de cela n'est collecté. Le fichier porte `development`, comme Xcode l'écrit ; la signature de distribution le remplace par `production`, à contrôler sur l'archive (`codesign -d --entitlements - Pulse.app`). `make lint` vérifie la présence du droit.
- Texte d'autorisation de lecture d'Apple Santé (`NSHealthShareUsageDescription`, en français dans `Pulse/Info.plist`, en français et en anglais dans `Pulse/InfoPlist.xcstrings`) : il cite tout ce que `HealthKitTypes.read` demande (sommeil, variabilité et fréquence cardiaques, VO2 max, entraînements avec leur distance et leur tracé, poids, masse grasse, taille, date de naissance, sexe) et dit, comme la politique de confidentialité, que ce qui est lu dans Apple Santé reste sur l'iPhone alors que ce que l'utilisateur saisit ou valide et les scores calculés se synchronisent par son iCloud privé. Si un type lu s'ajoute, reprends ce texte et la politique.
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

À coller dans « Notes » de la section Informations de revue. Laisser « Connexion requise » décoché : il n'y a pas de compte. Le bloc anglais collé pour la 1.0.6 (10), le 3 décembre 2026, faisait 3 534 caractères. Mis à jour le 9 décembre 2026 pour la 1.0.7 (règles lues pour le cycle, annonces d'allure, bilan du dimanche, douleurs, dose par kilo) : 3 924 caractères. Mis à jour le 22 décembre 2026 pour les statistiques d'usage anonymes (paragraphes d'introduction et PRIVACY) : 3 984 caractères, à recoller en entier. Depuis la 1.0.6, l'app suit la langue de l'appareil (anglais par défaut) : les intitulés y sont en anglais, le français entre parenthèses (limite d'App Store Connect : 4 000). Garder cette marge en le modifiant.

### English (pasted in App Review notes)

```
Pulse is a fitness and recovery app in English and French: it follows the device language, with English as the fallback (labels below are given in English, French in parentheses). There is no account and no sign-in.

HEALTH DATA
Pulse reads from Apple Health: sleep, HRV (SDNN), resting heart rate, heart rate, VO2 max (read on demand for the fitness age, a training benchmark, never stored), menstrual flow (only if the user turns on cycle tracking in Settings, off by default; read on demand, never stored), workouts (all activity types, counted in training load), body mass, body fat and, once at onboarding to prefill the profile, height, date of birth and sex. It writes: strength workouts (with estimated active energy), runs recorded with Pulse (GPS distance and route) and supplement intakes. Every permission is optional.

LOCATION AND BACKGROUND MODES
Location ("While Using the App") is used only for a run the user starts in Pulse: to check GPS on the run's start screen, then to measure distance and draw the route. The "location" background mode keeps that run tracking while the screen is locked, until the run ends. The "audio" mode is only for spoken announcements during a run (each kilometre, each block of a guided interval run, and when the pace leaves the target). Without location, a run records time only. GPX export happens only when the user taps "Export as GPX".

CAMERA, PHOTOS AND FACE ID
Camera on demand only; imports use the system photo picker. A workout photo is saved to Photos only via "Save Image" in the share sheet. Body photos stay on the device, locked by Face ID or the passcode. Metadata, including location, is removed from every image.

PRIVACY (guideline 5.1.3)
Values read from Apple Health stay in an on-device store and are never written to iCloud. The user's private iCloud database only holds what the user types and what Pulse computes (workouts, runs and their simplified route, supplements, program, check-ins, evening journal, pain episodes, scores, workout photos). Body photos never leave the iPhone. No ads, no third-party SDK. Only anonymous usage stats (no ID, no health data) go to the developer's server in France; Settings > About turns them off. Details: https://pulserecovery.app/confidentialite. Support: https://pulserecovery.app/support. Export and full erase: Profile > My data.

NOTIFICATIONS, SIRI AND RATINGS
All notifications are optional (rest timer, morning score, check-in reminder, Sunday weekly review, supplement, bedtime and body photo reminders). Siri shortcuts give the score, an exercise's estimated 1RM, this month's records and this week's workouts, start a workout or a run and log a supplement; the score, the training answers and the supplement intake require the device to be unlocked. Pulse asks for a rating at most once per version, after the 5th workout or a new record, never during a workout or a run.

THE REVIEW DEVICE HAS NO HEALTH DATA, WHICH IS EXPECTED
The recovery score needs several nights of sleep, HRV and resting heart rate from an Apple Watch or similar. Without them, Today shows a calibration or check-in state (three questions) instead of a measured score. This is normal, not an error.

HOW TO SEE THE MAIN FEATURES WITHOUT HEALTH DATA
1. First launch: tap "Continue without a watch" (Continuer sans montre) or allow Apple Health as you wish, then fill in the short profile and goals screens.
2. Live workout: "Train" tab (Séance) > "Free workout" (Séance libre), add an exercise and log sets. Rest timer and recap work without Health data.
3. Supplements: Profile > "Supplements" > "Add a supplement", then "Taken". Pulse never suggests a dose: a per-kg dose is only computed from a ratio the user enters.
4. Run: "Train" > "Run", allow location, then "Go". Distance needs GPS outdoors.
5. Export and delete: Profile > "My data".

Pulse is not a medical device, pain and cycle tracking included: they only adapt training. The notice appears at onboarding and in Settings.
```

### Français (même contenu, pour mémoire)

```
Pulse est une app de forme et de récupération en français. Il n'y a ni compte ni connexion.

DONNÉES DE SANTÉ
Pulse lit dans Apple Santé : le sommeil, la VFC (SDNN), la fréquence cardiaque au repos, la fréquence cardiaque, la VO2 max (lue à la demande pour l'âge de forme, un repère d'entraînement, jamais stockée), les règles (seulement si l'utilisateur active le suivi du cycle dans les réglages, coupé par défaut ; lues à la demande, jamais stockées), les entraînements (tous types, comptés dans la charge), le poids, la masse grasse et, une seule fois à l'accueil pour préremplir le profil, la taille, la date de naissance et le sexe. Pulse écrit : les séances de musculation (avec l'énergie active estimée), les courses faites avec Pulse (distance GPS et tracé) et les prises de compléments. Chaque autorisation est facultative.

LOCALISATION ET MODES D'ARRIÈRE-PLAN
La localisation (« Lorsque l'app est active ») ne sert qu'à une course lancée dans Pulse : vérifier le GPS sur l'écran de départ, puis mesurer la distance et tracer le parcours. Le mode d'arrière-plan « location » garde le suivi écran verrouillé jusqu'à la fin de la course. Le mode « audio » ne sert qu'aux annonces vocales d'une course (chaque kilomètre, chaque bloc d'un fractionné guidé, et quand l'allure sort de la cible). Sans localisation, la course n'enregistre que le temps. L'export GPX n'a lieu que si l'utilisateur touche « Exporter en GPX ».

CAMÉRA, PHOTOS ET FACE ID
Caméra seulement à la demande ; l'import passe par le sélecteur de photos du système. Une photo de séance n'est enregistrée dans Photos que par « Enregistrer l'image » dans la feuille de partage. Les photos de corps restent sur l'appareil, verrouillées par Face ID ou le code. Les métadonnées, dont la position, sont retirées de chaque image.

CONFIDENTIALITÉ (règle 5.1.3)
Les valeurs lues dans Apple Santé restent dans un stockage local et ne sont jamais écrites dans iCloud. La base iCloud privée de l'utilisateur ne contient que ce qu'il saisit et ce que Pulse calcule (séances, courses et leur tracé simplifié, compléments, programme, check-ins, journal du soir, douleurs signalées, scores, photos de séance). Les photos de corps ne quittent jamais l'iPhone. Aucune publicité, aucun SDK tiers. Seules des statistiques d'usage anonymes (écrans, fonctions ; sans identifiant ni donnée de santé) partent vers le serveur du développeur en France ; Paramètres > À propos les coupe. Détails : https://pulserecovery.app/confidentialite. Assistance : https://pulserecovery.app/support. Export et effacement complet : Profil > Mes données.

NOTIFICATIONS, SIRI ET NOTES
Toutes les notifications sont facultatives (fin de repos, score du matin, rappel de check-in, bilan de la semaine le dimanche, rappels de compléments, du coucher et des photos de corps). Les raccourcis Siri donnent le score, le 1RM estimé d'un exercice, les records du mois et les séances de la semaine, lancent une séance ou une course et enregistrent une prise de complément ; le score, les réponses sur l'entraînement et la prise demandent un appareil déverrouillé. Pulse demande une note au plus une fois par version, après la 5e séance ou un nouveau record, jamais pendant une séance ou une course.

L'APPAREIL DE REVUE N'A PAS DE DONNÉES DE SANTÉ, C'EST NORMAL
Le score de récupération demande plusieurs nuits de sommeil, de VFC et de FC au repos venant d'une Apple Watch ou équivalent. Sans elles, Aujourd'hui affiche un état de calibration ou de check-in (trois questions) au lieu d'un score mesuré. C'est normal, pas une erreur.

VOIR LES FONCTIONS PRINCIPALES SANS DONNÉES DE SANTÉ
1. Premier lancement : toucher « Continuer sans montre » ou autoriser Apple Santé au choix, puis remplir les courts écrans de profil et d'objectifs.
2. Séance en direct : onglet « Séance » > « Séance libre », ajouter un exercice et noter des séries. Le minuteur de repos et le récap fonctionnent sans données de santé.
3. Compléments : Profil > « Compléments » > « Ajouter un complément », puis « Pris ». Pulse ne propose jamais de dose : une dose par kilo n'est calculée qu'à partir d'un ratio saisi par l'utilisateur.
4. Course : « Séance » > « Courir », autoriser la localisation, puis « Partir ». La distance demande le GPS en extérieur.
5. Export et suppression : Profil > « Mes données ».

Pulse n'est pas un dispositif médical, suivi des douleurs et du cycle compris : ils n'adaptent que l'entraînement. L'avertissement apparaît à l'accueil et dans les Réglages.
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

À coller pour la 1.0.7 (10 décembre 2026). L'ancien, collé avec la 1.0.6 : « Nouveau : fractionné guidé avec annonces vocales, kilos ou livres, et Pulse en anglais. Un score de récupération chaque matin, tes données Santé restent sur ton iPhone. »

```
Nouveau : blocs d'entraînement, âge de forme, douleurs, bilans de la semaine et de l'année. Un score de récupération chaque matin, tes données Santé sur ton iPhone.
```

164 caractères (171 octets).

### Description

À coller avec la 1.0.7 : elle cite les fonctions de la 1.0.7 (blocs, douleurs, cycle, bibliothèque et fiches d'exercice, âge de forme, bilans de la semaine et de l'année, allure cible, objectif de poids, dose par kilo et fiche de complément, nouveaux raccourcis Siri).

```
Pulse t'aide à décider comment t'entraîner aujourd'hui, à partir de ta nuit.

SCORE DE RÉCUPÉRATION
Chaque matin, Pulse lit ton sommeil, ta variabilité cardiaque (VFC) et ta fréquence cardiaque au repos dans Apple Santé, et les compare à ta propre ligne de base. Tu vois un score et ce qui l'explique. Pas de montre ? Un check-in de trois questions prend le relais. L'écran Nuit détaille tes phases de sommeil, l'écart à ton objectif et la régularité de ton coucher, que Pulse peut te rappeler chaque soir. Si tu l'actives, Pulse tient compte de ton cycle : en phase lutéale, ta VFC et ta FC au repos sont comparées à celles de tes cycles précédents.

SÉANCES DE MUSCULATION
Un programme adapté à ton niveau, ton matériel et tes limitations, organisé si tu veux en bloc de 4 à 8 semaines qui monte en intensité, avec une semaine de décharge prévue et un bilan de fin de bloc. Séance live avec chrono de repos, séries, records et récap. Pulse ajuste la séance du jour à ta récupération et n'augmente les charges que si ta ligne de base le permet. Quand un exercice plafonne, il te propose une variante. Signale une douleur : la séance du jour épargne la zone, puis Pulse t'aide à reprendre pas à pas. Séance libre, séance passée ou import depuis Hevy.

BIBLIOTHÈQUE D'EXERCICES
Cherche par nom, muscle ou matériel, même avec une faute de frappe, filtre et garde tes favoris en tête. Chaque exercice du catalogue a sa silhouette animée, ses prises et variantes avec ce qu'elles changent, le rôle de chaque muscle et ta progression. Chaque muscle a sa fiche, avec tes séries de la semaine.

PLANNING ET STATISTIQUES
Ton planning avec tes routines et tes jours de course, ta charge d'entraînement sur 28 jours, tes courbes de VFC et de fréquence cardiaque, tes muscles travaillés, ton assiduité et tes records. Tes courses et sorties à vélo d'Apple Santé comptent dans la charge. L'âge de forme compare ta VO2 max à la moyenne de chaque âge. Chaque dimanche, le bilan de ta semaine ; en décembre et en janvier, ton année avec Pulse. Ta courbe de poids montre ton poids visé.

COURSE GPS
Lance ta course du jour, son objectif ajusté à ta récupération : distance, allure et temps par kilomètre, annonces vocales, suivi sur l'écran verrouillé, et une alerte quand tu sors de ton allure cible. Puis ton tracé, ton meilleur segment sur 5 km, 10 km et semi-marathon, et l'export GPX. Fractionné guidé : échauffement, efforts en temps ou en distance, récupérations et retour au calme, annoncés bloc par bloc. Ta position ne sert qu'à la course que tu lances.

PHOTOS DE PROGRESSION PRIVÉES
Ajoute des photos à tes séances et à tes courses : elles restent dans ton iCloud privé. Tes photos de corps (face, profil, dos) ne quittent jamais ton iPhone : ni iCloud, ni sauvegarde. Elles se verrouillent avec Face ID et se comparent côte à côte ou en superposition.

PARTAGE
Ta séance, ta course, ta nuit, tes records ou ton bilan en une image prête pour une story, ou en sticker sans fond.

COMPLÉMENTS
Créatine, vitamine D, magnésium… : suis tes prises, ton stock et ta régularité, avec des rappels et une fiche par complément. Pulse ne conseille jamais de dose ; il calcule la tienne selon ton poids si tu saisis un ratio par kilo.

WIDGETS ET SIRI
Ton score et ta séance du jour sur l'écran d'accueil et l'écran verrouillé, ta séance ou ta course en cours en Live Activity. Demande à Siri ton score, ton 1RM, tes records du mois ou tes séances de la semaine, démarre ta séance, note ta créatine ou lance ta course.

TES DONNÉES
Pas de compte, pas de publicité ; aucun serveur ne reçoit tes données de santé. Les valeurs lues dans Apple Santé restent sur ton iPhone. Ce que tu saisis et ce que Pulse calcule se synchronise dans ton iCloud privé, auquel personne d'autre n'a accès. Tu exportes tout en JSON ou CSV, ou tu effaces tout, depuis l'app.

Pulse n'est pas un dispositif médical. Le score, l'âge de forme et les ajustements sont des repères d'entraînement, pas un avis médical.
```

3 971 caractères (4 091 octets), limite 4 000 (22 décembre 2026, « Tes données » sans « aucune analytics »). Comptés avec Python (`len()` sur le texte entre les balises, sans le saut de ligne final).

Points à contrôler avant de coller : chaque fonction citée existe dans le build soumis (widgets, écran verrouillé, Live Activity, import Hevy, rappels de compléments, course GPS, allure cible et export GPX, photos de séance et photos de corps, objectif de sommeil et rappel de coucher, partage, plateau, raccourcis Siri, blocs, douleurs, cycle, recherche et filtres de la bibliothèque, favoris, silhouettes animées, fiches de muscle, âge de forme, bilans de la semaine et de l'année, objectif de poids, dose par kilo, fiche de complément). Le meilleur segment des records de course est calculé pour les courses suivies dans Pulse et pour celles d'Apple Santé qui ont des échantillons de distance ou un tracé (#88) ; une course sans l'un ni l'autre garde l'allure moyenne. Les silhouettes animées couvrent les exercices du catalogue ; un exercice créé par l'utilisateur garde une icône, d'où « chaque exercice du catalogue ».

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
New: training blocks, fitness age, pain reports, weekly and yearly reviews. A recovery score every morning, with your Apple Health data kept on your iPhone.
```

156 caractères, à coller pour la 1.0.7 (10 décembre 2026) dans les fiches English (U.S.) et (U.K.). L'ancien : « Now in English. A recovery score every morning, workouts adjusted to your night, guided intervals and GPS runs, with your Apple Health data kept on your iPhone. »

### Description (4,000 characters max)

```
Pulse helps you decide how to train today, based on last night.

RECOVERY SCORE
Every morning, Pulse reads your sleep, heart rate variability (HRV) and resting heart rate from Apple Health, and compares them with your own baseline. You see a score and what explains it. No watch? A three-question check-in takes over. The Night screen breaks down your sleep stages, the gap to your sleep goal and how regular your bedtime is, and Pulse can remind you of it every evening. If you turn it on, Pulse takes your cycle into account: in the luteal phase, your HRV and resting heart rate are compared with your previous cycles.

STRENGTH WORKOUTS
A program fitted to your level, your equipment and your limitations, organized if you like as a 4 to 8 week block that builds intensity, with a planned deload week and an end-of-block review. Live workouts with a rest timer, sets, PRs and a recap. Pulse adjusts today's workout to your recovery, and only raises the weights when your baseline allows it. When an exercise stalls, it suggests a variation. Report a pain: today's workout spares that area, then Pulse helps you ease back in step by step. Free workouts, past workouts and Hevy import too.

EXERCISE LIBRARY
Search by name, muscle or equipment, even with a typo, filter, and keep your favorites at the top. Every exercise in the catalog has an animated figure, its grips and variations with what each one changes, the role of every muscle and your progress. Every muscle has its own page, with your sets this week.

PLANNING AND STATS
Your weekly plan with your routines and run days, your training load over 28 days, your HRV and heart rate trends, the muscles you worked, your consistency and your PRs. Runs and rides from Apple Health count toward your load. Fitness age compares your VO2 max with the average for each age. Every Sunday, your weekly review; in December and January, your year with Pulse. Your weight chart shows your goal weight.

GPS RUNS
Start today's run, with its goal adjusted to your recovery: distance, pace and splits, voice announcements, lock screen tracking, and an alert when you leave your target pace. Then your route, your best 5K, 10K and half-marathon segments, and GPX export. Guided intervals: warm-up, efforts by time or distance, recoveries and cool-down, announced block by block. Your location is only used for the run you start.

PRIVATE PROGRESS PHOTOS
Add photos to your workouts and runs: they stay in your private iCloud. Your body photos (front, side, back) never leave your iPhone: no iCloud, no backup. They lock with Face ID and compare side by side or overlaid.

SHARING
Share your workout, run, night, PRs or review as an image ready for a story, or as a transparent sticker.

SUPPLEMENTS
Creatine, vitamin D, magnesium…: track your intakes, your stock and your consistency, with reminders and a page for each supplement. Pulse never recommends a dose; it works out yours from your weight if you enter a per-kilogram ratio.

WIDGETS AND SIRI
Your score and today's workout on the Home Screen and Lock Screen, and your ongoing workout or run as a Live Activity. Ask Siri for your score, your 1RM, this month's PRs or this week's workouts, start today's workout, log your creatine or start a run.

YOUR UNITS, YOUR LANGUAGE
Pulse is available in English and French. Weights in kilograms or pounds, distances in kilometers or miles depending on your region.

YOUR DATA
No account, no ads, and no server ever receives your health data. The values Pulse reads from Apple Health stay on your iPhone. What you enter and what Pulse calculates syncs to your private iCloud, which no one else can access. Export everything as JSON or CSV, or delete everything, right from the app.

Pulse is not a medical device. The score, fitness age and adjustments are training guidance, not medical advice.
```

3 839 caractères (3 841 octets), limite 4 000 (22 décembre 2026, « Your data » sans « no analytics »), à coller avec la 1.0.7 dans les fiches English (U.S.) et (U.K.). Mêmes points à contrôler que la description française.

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

## 5 quater. Prochaine soumission : âge de forme

Note du 6 décembre 2026, à reprendre avec la première version qui contient l'âge de forme (carte de Stats, vue Biométrie).

- **Nouveau type lu dans Apple Santé : la VO2 max** (`HKQuantityType(.vo2Max)`), lue à la demande sur 180 jours, jamais
  stockée ni synchronisée. Le texte d'autorisation (`NSHealthShareUsageDescription`, français et anglais), la politique de
  confidentialité (`docs/confidentialite/`, française et anglaise, datées du 6 décembre 2026) et les notes pour la revue (§4)
  la citent déjà. Les réponses de confidentialité (§1) ne changent pas : rien ne quitte l'iPhone.
- **Notes pour la revue** : recoller le paragraphe « HEALTH DATA » du §4, qui cite maintenant la VO2 max.
- **Vocabulaire** : « âge de forme » en français, « Fitness age » en anglais, toujours présenté comme un repère d'entraînement,
  pas un avis médical. Ne jamais écrire « âge biologique », « âge du cœur » ni « âge réel » dans la fiche, les nouveautés ou
  les captures : Pulse n'est pas un dispositif médical (règle 1.4.1).
- **Nouveautés, proposition** : « Âge de forme : Pulse compare ta VO2 max d'Apple Santé à la moyenne des gens de chaque âge.
  Un repère d'entraînement, dans Stats, vue Biométrie. » / "Fitness age: Pulse compares your Apple Health VO2 max with the
  average for each age. A training benchmark, in Stats, Biometrics."
- **Source à citer si la revue la demande** : registre FRIEND (Kaminsky et al., Mayo Clinic Proceedings, 2015), VO2 max
  moyenne par décennie et par sexe, tests sur tapis aux États-Unis. Elle est écrite dans l'écran de détail.

## 5 quinquies. Soumission de la 1.0.7

Préparé le 9 décembre 2026 contre `master` 81d595c5 (jusqu'aux PR #255 à #261, fusionnées le 9 décembre), envoyé sur TestFlight en **1.0.7 (27)** : c'est le build à choisir pour la soumission. Les notes pour la revue (§4) sont à recoller en entier ; le §5 quater (âge de forme) reste valable. Les fiches d'exercice et la recherche (#259 à #261) ne demandent aucune permission nouvelle : rien à ajouter aux notes pour la revue.

- **Nouveau type lu dans Apple Santé depuis la 1.0.6 : les règles** (`HKCategoryType(.menstrualFlow)`), seulement si l'utilisateur active le cycle, lues à la demande, jamais stockées. Le texte d'autorisation (`Pulse/InfoPlist.xcstrings`) et la politique de confidentialité (`docs/confidentialite/`) le disent déjà ; les réponses de confidentialité (§1) ne changent pas.
- **Schéma CloudKit** : à déployer en production avant la soumission (§6), sinon la synchro iCloud ne marche pas.
- **Vocabulaire** : douleurs et cycle restent des aides à l'entraînement, jamais un avis médical ni un « suivi de santé » (règle 1.4.1).

### Nouveautés (fiche française), 1688 caractères

```
Nouveautés de la 1.0.7

• Ton année avec Pulse : tes séances, tes records et ta régularité de l'année, en quelques pages à partager. Dans Stats en décembre et en janvier, et dans Profil.
• Âge de forme : Pulse compare ta VO2 max d'Apple Santé à la moyenne de chaque âge. Un repère d'entraînement, dans Stats, vue Biométrie.
• Blocs : un programme de 4 à 8 semaines qui monte en intensité, avec une semaine de décharge prévue et un bilan de fin de bloc.
• Allure cible : en course, Pulse te prévient quand tu sors de ton allure, et raccourcit la sortie longue les jours de fatigue.
• Bilan de la semaine : chaque dimanche, ta semaine sur une feuille à partager. Les bilans passés sont dans Stats.
• Douleurs : signale une douleur, la séance du jour s'adapte, puis Pulse t'aide à reprendre pas à pas.
• Cycle, si tu l'actives : en phase lutéale, ta VFC et ta FC au repos sont comparées à celles de tes cycles précédents.
• Objectif de poids, tracé sur ta courbe.
• Fiches d'exercice plus riches : les prises et variantes et ce qu'elles changent, le rôle de chaque muscle, et une fiche par muscle avec tes séries de la semaine.
• Bibliothèque : recherche par nom, muscle ou matériel, même avec une faute de frappe, et des filtres (muscle, matériel, isolation, favoris).
• Exercices favoris, en tête de la bibliothèque, et une silhouette animée pour chaque exercice.
• Un son quand tu bats un record, le repos en plein écran et un son à la fin du repos.
• Dose de compléments calculée selon ton poids, et une fiche pour chaque complément.
• Thème clair, sombre ou système.
• Premier lancement, séance, planning, nuit, stats, compléments et paramètres redessinés, et de nombreuses corrections.
```

### What's New (fiches English (U.S.) et (U.K.)), 1549 characters

```
What's new in 1.0.7

• Your year with Pulse: your workouts, records and consistency of the year, in a few pages to share. In Stats in December and January, and in Profile.
• Fitness age: Pulse compares your Apple Health VO2 max with the average for each age. A training benchmark, in Stats, Biometrics.
• Training blocks: a 4 to 8 week program that builds intensity, with a planned deload week and an end-of-block review.
• Target pace: during a run, Pulse tells you when you leave your pace, and shortens the long run on tired days.
• Weekly review: every Sunday, your week on one card to share. Past reviews are in Stats.
• Pain: report a pain, today's workout adapts, then Pulse helps you ease back in step by step.
• Cycle, if you turn it on: in the luteal phase, your HRV and resting heart rate are compared with your previous cycles.
• Weight goal, drawn on your weight chart.
• Richer exercise pages: grips and variations and what each one changes, the role of every muscle, and a page per muscle with your sets this week.
• Library: search by name, muscle or equipment, even with a typo, and filters (muscle, equipment, isolation, favorites).
• Favorite exercises at the top of the library, and an animated figure for every exercise.
• A sound when you beat a record, a full-screen rest timer and a sound when rest ends.
• Supplement doses based on your weight, and a detail page for each supplement.
• Light, dark or system theme.
• Redesigned first launch, workout, planning, night, stats, supplements and settings screens, and many fixes.
```

## 5 sexies. Prochaine soumission : statistiques d'usage anonymes

Done with 1.0.8 on 26 December 2026: see §5 septies.

Note du 22 décembre 2026, à reprendre avec la première version qui embarque les statistiques d'usage (`docs/analytics.md`). Jusque-là, les builds publiés n'envoient rien.

**À changer à la main dans App Store Connect** (l'app › Confidentialité de l'app / App Privacy), juste avant de soumettre cette version :

1. « Modifier » les types de données, puis « Oui, nous collectons des données de cette app ».
2. Cocher **Données d'utilisation › Interactions avec le produit** et **Localisation › Localisation approximative**. Rien d'autre : surtout pas Santé et forme, Identifiants (ni identifiant d'appareil ni identifiant utilisateur), Diagnostics ou Contenu de l'utilisateur.
3. Pour chacun des deux : usage **Analyse** seulement ; **Lié à l'identité de l'utilisateur : Non** ; **Utilisé pour le suivi : Non**.
4. Publier les réponses. Elles s'affichent aussitôt sur la fiche publiée : les publier en avance ne pose pas de problème (on déclare plus que ce qu'envoie l'ancien build), les publier en retard si.
5. Ne pas ajouter de demande App Tracking Transparency ni de `NSUserTrackingUsageDescription` : rien n'est utilisé pour le suivi.
6. Notes pour la revue (§4) et description (§5, §5 bis) : recoller les blocs mis à jour le 22 décembre 2026 (paragraphes PRIVACY / CONFIDENTIALITÉ, « Tes données » / « Your data »).
7. Vérifier que la politique de confidentialité en ligne (`https://pulserecovery.app/confidentialite` et `/en/privacy`) est celle du 22 décembre 2026, avec la section « Statistiques d'usage anonymes » : elle part avec la fusion de la PR (GitHub Pages, dossier `docs/`).
8. Après la sortie : ouvrir le tableau de bord Umami (site « Pulse iOS ») et vérifier que les écrans et les événements arrivent, et que rien n'arrive quand le réglage est coupé.

- **Nouveautés, proposition** : « Statistiques d'usage anonymes, pour savoir quoi améliorer : jamais tes données de santé, et tu peux les couper dans Paramètres › À propos. » / "Anonymous usage statistics, to know what to improve: never your health data, and you can turn them off in Settings › About."
- **Ce qui ne change pas** : aucune nouvelle permission iOS, aucun nouveau type lu dans Apple Santé, chiffrement toujours exempt (HTTPS du système, §3).

## 5 septies. 1.0.8 submission

Submitted to App Review on 26 December 2026: **1.0.8 (20)**, built from `master` at `1360ddde` (pull requests up to #359). Release is automatic once Apple approves it, for all users at once (no phased release). This is the first version with anonymous usage statistics, so the steps of §5 sexies were done with it.

What was set in App Store Connect that day:

- **App Privacy** (§1): answers published. The product page now shows "Data Not Linked to You" with Usage Data (Product Interaction) and Location (Coarse Location), both for Analytics only, not linked to the user and not used for tracking.
- **Privacy Policy URL of the French listing**: it still pointed to `https://d-seonay.github.io/kairos/confidentialite/`, a 404 page, and the live 1.0.7 French listing links to it. It is now `https://pulserecovery.app/confidentialite`, like the English listings. App Store Connect releases this change with 1.0.8.
- **Review notes** (§4) and **descriptions** (§5, §5 bis): pasted again from this document for French, English (U.S.) and English (U.K.). Promotional texts, keywords and screenshots were left as they were.
- **Localizations**: French (primary), English (U.S.) and English (U.K.), the same three as the live listing. Arabic and Bangla were listed on the 1.0.8 version with outdated French text (the description from before the analytics change and, for Bangla, the What's New of 1.0.7): both were removed before submitting. In the language menu, a click that lands on "Add <language>" creates such a localization, so look at the menu before each submission.
- **CloudKit**: the production schema was still not deployed (the Development environment only had the `Users` record type that day), so iCloud sync stays off for App Store users, as in 1.0.7. The steps are in §6 and need no new build.

### What's New, French listing (2,678 characters)

```
Nouveautés de la 1.0.8

• Faire une pause : vacances, maladie ou raison perso, mets ton planning en pause depuis Planning. Tes séances prévues ne comptent plus comme manquées, tes semaines d'affilée ne sont pas cassées, et après une maladie la première séance de chaque exercice reprend 10 % plus léger.
• Horaires d'une séance passée : corrige le début et la fin dans Historique › Modifier. La durée, les stats et Apple Santé suivent.
• Séance en direct plus lisible : détails sur toute la largeur, « 2/3 » dans l'anneau, bouton « Disques à charger », repos en grand et effort ressenti (RPE) traduit en répétitions en réserve.
• Course : le temps ou la distance qu'il reste avant l'objectif, « Pause » en bouton principal et les annonces vocales dans la barre du haut.
• Widgets : bien affichés en mode teinté, transparent et en StandBy, vrai bouton « Démarrer », jours de la semaine sous le widget Régularité et repères de charge à leur vraie place.
• Journal du soir : « Rien de particulier » en premier, tags rangés en Habitudes et État, et la carte se replie une fois la soirée notée.
• Photos : cadres en portrait, carte avant / après en tête, poids entre deux dates, et tu passes d'une date à l'autre d'un glissement.
• Écrans de détail plus clairs : séries numérotées dans l'historique, consignes en premier sur la fiche d'exercice, 1RM de chaque séance, page muscle en liste, courbe de VO2 max et durée du stock de chaque complément.
• Moins de suppressions par erreur : une série validée, une pesée, un bloc de fractionné, un bloc d'entraînement ou un objectif demandent une confirmation, et un bouton « Retirer » visible pour corriger une séance.
• Accès à Apple Santé coupé : Pulse te le dit et t'aide à vérifier l'accès. Moins de jargon : « effort ressenti » au lieu de RPE, et la charge expliquée.
• « D'affilée » au lieu de « série » pour ta régularité, partout dans l'app.
• Meilleurs contrastes, calendrier du mois plus facile à toucher, grands textes mieux gérés, et le rouge réservé à ce qui demande d'agir.
• Premier lancement plus fluide : les écrans s'enchaînent en glissant, et la lecture de tes nuits se coche étape par étape.
• Effort ressenti : une seule façon de le noter, en grandes cases, après une séance, après une course et pour chaque série.
• Accueil : le bouton du jour (séance, course, mobilité ou reprise) reste en bas de l'écran. Bibliothèque, historique et import Hevy en cartes, et des stats qui disent pourquoi une tuile est vide.
• Statistiques d'usage anonymes, pour savoir quoi améliorer : jamais tes données de santé, et tu peux les couper dans Paramètres › À propos.
• Nouvelle animation du squat barre et de nombreuses corrections.
```

### What's New, English (U.S.) and English (U.K.) listings (2,312 characters)

```
What's new in 1.0.8

• Take a break: holidays, illness or personal reasons, pause your plan from Planning. Your planned workouts no longer count as missed, your streak is not broken, and after an illness the first session of each exercise restarts 10% lighter.
• Session times: fix the start and end of a past workout in History › Edit. Duration, stats and Apple Health follow.
• Clearer live workout: details across the full width, "2/3" in the ring, a "Plates to load" button, rest in large type, and perceived effort (RPE) explained in reps in reserve.
• Runs: the time or distance left to your goal, Pause as the main button, and voice announcements in the top bar.
• Widgets: they look right in tinted, clear and StandBy modes, with a real Start button, the days of the week under the streak widget and load markers in their true place.
• Evening journal: "Nothing special" comes first, tags are grouped, and the card folds once the evening is logged.
• Photos: portrait frames, a before / after card at the top, your weight between two dates, and a swipe to go from one date to the next.
• Clearer detail screens: numbered sets in History, cues first on the exercise sheet, the 1RM of each session, the muscle page as a list, a VO2 max curve and how long each supplement's stock lasts.
• Fewer accidental deletions: a completed set, a weigh-in, an interval block, a training block or a goal now ask for confirmation, and a visible Remove button when you edit a workout.
• Apple Health access turned off: Pulse tells you and helps you check it. Less jargon: "perceived effort" instead of RPE, and training load explained.
• Better contrast, an easier-to-tap month calendar, better support for large text, and red kept for what needs action.
• Smoother first launch: screens slide into one another, and the reading of your nights ticks off step by step.
• Perceived effort: one way to rate it, with large buttons, after a workout, after a run and for each set.
• Today: the day's button (workout, run, mobility or resume) stays at the bottom of the screen. Library, History and Hevy import as cards, and stats that say why a tile is empty.
• Anonymous usage statistics, to know what to improve: never your health data, and you can turn them off in Settings › About.
• New back squat animation and many fixes.
```

## 6. Avant de soumettre

À cocher par Mathéo (spec M8 §10).

- [ ] La branche `m8-confidentialite` est fusionnée dans `master`.
- [ ] GitHub Pages est activé : dépôt, Settings, Pages, source `master`, dossier `/docs`.
- [ ] `https://pulserecovery.app/confidentialite` et `https://pulserecovery.app/support` répondent, sans erreur 404, et le lien « Politique de confidentialité » de Profil, Mes données ouvre bien la première.
- [ ] Un build contenant M8a (manifestes de confidentialité, déplacement des données Apple Santé) est installé sur l'iPhone, et l'historique (scores, courses, pesées) est intact après la mise à jour.
- [ ] Le test de restauration est fait : désinstaller, réinstaller, retrouver séances, compléments, programme et scores depuis iCloud. Les courses et le poids reviennent par une nouvelle lecture d'Apple Santé ; le détail brut des nuits passées ne revient pas (attendu).
- [ ] 14 jours d'usage sans perte de donnée ni plantage.
- [ ] M8b (accessibilité) fusionnée, `AccessibilityAuditUITests` lancé sur l'iPhone et la liste de vérification VoiceOver passée (`docs/app-store/verification-accessibilite.md`, ajouté par M8b).
- [ ] App Store Connect : réponses de confidentialité du §1 (« Données collectées » : interactions avec le produit et localisation approximative, non liées, sans suivi, dès la version avec statistiques), questionnaire de classification (§2), chiffrement exempt (§3), notes pour la revue (§4), textes et URL de la fiche (§5).
- [ ] Les captures d'écran sont prises (iPhone) et chargées.
- [ ] Statut d'opérateur DSA renseigné si l'app est proposée dans l'Union européenne.
- [ ] Tarif et pays de disponibilité choisis.
- [ ] Schéma CloudKit déployé en production. Le 9 décembre 2026 encore, la console de `iCloud.fr.seonay.pulse` ne montre que le type `Users`, en développement comme en production (l'export du schéma de développement fait 356 octets). Sans ce déploiement, la synchro iCloud ne marche pas pour les builds TestFlight et App Store. Un simple build Debug ne suffit pas : il ne crée en développement que les types et les champs qui ont déjà reçu une valeur sur l'iPhone, et les autres manqueraient en production. Dans l'ordre :
  1. Lancer un build **Debug** depuis Xcode sur l'iPhone (un build TestFlight synchronise avec la production, où le schéma ne se crée pas).
  2. Profil › Mes données › Outils de développement › Données (debug) › « Créer le schéma CloudKit (développement) ». Attendre « Schéma CloudKit créé en développement : 19 types. ». Une erreur s'affiche dans la section Stockage du même écran.
  3. CloudKit Console › `iCloud.fr.seonay.pulse` › environnement **Development** › Schema › Record Types : vérifier les 19 types et leurs champs (`CD_` + nom de la propriété, par exemple `CD_rpeEnabled`, `CD_goalWeightKg`, `CD_goalReps`, `CD_goalSetAt` et `CD_isFavorite` sur `CD_StoredExerciseSettings`, `CD_targetWeightKg` sur `CD_StoredProfile`, `CD_blockWeeks` et `CD_blockStartDayKey` sur `CD_StoredProgram`) :
     `CD_StoredProfile`, `CD_StoredProgram`, `CD_StoredRoutineDay`, `CD_StoredRoutineExercise`, `CD_StoredUserExercise`, `CD_StoredWorkoutSession`, `CD_StoredWorkoutSet`, `CD_StoredScheduledDay`, `CD_StoredDailyRecovery`, `CD_StoredCheckIn`, `CD_StoredSupplement`, `CD_StoredSupplementIntake`, `CD_StoredBodyMeasurement`, `CD_StoredPersonalRecord`, `CD_StoredExerciseSettings`, `CD_StoredRunTrack`, `CD_StoredSessionPhoto`, `CD_StoredJournalEntry`, `CD_StoredPainEpisode`. Ce sont les modèles synchronisés de `PersistenceStack.syncedModels` ; les données locales (caches Apple Santé, séance en cours, brouillons de course) n'y sont pas, c'est normal.
  4. « Deploy Schema Changes… » vers la production, puis vérifier les mêmes types dans l'environnement **Production**.
  5. Attention : ce déploiement est définitif. Un type ou un champ déployé en production ne peut plus être supprimé ; une prochaine version du schéma (le fractionné, #94) ne pourra qu'en ajouter. Refaire les étapes 1 à 4 après chaque changement de schéma.
- [ ] Un build TestFlight récent est sélectionné pour la soumission, puis soumission à la revue.
- [ ] Si la revue rejette l'app faute de données de santé de test : plan B, un mode démo (hors périmètre de M8).

## 7. Next submission: sharing a program by link

Note of 27 December 2026, for the first version that shares a program by link (issue #368, design in `docs/superpowers/specs/2026-12-26-program-share-link-design.md`).

- **Before submitting**: the site must already serve the two pages (`/p`, `/en/p`) and the associated domain file. `curl -sI https://pulserecovery.app/.well-known/apple-app-site-association` answers 200 with `content-type: application/json` and no `location`, and `https://app-site-association.cdn-apple.com/a/v1/pulserecovery.app` (Apple's cache, which an iPhone reads when the app is installed or updated) returns the same file. Without it a shared link opens the page of the site instead of the app; the « J'ai déjà Pulse » button of that page still opens the app.
- **What's New, proposal**: « Partage de programme : envoie ton programme par un lien. La personne le voit sur une page, l'ouvre dans Pulse et l'ajoute en un geste. Dans Séance, Mon programme. » / "Program sharing: send your program as a link. The other person sees it on a page, opens it in Pulse and adds it in one tap. In Train, My program."
- **Review notes** (§4), one paragraph to add: "PROGRAM SHARING: Train tab, My program, Share program creates a link that holds the program itself, after the # of the address (days, exercises, sets and rest). Nothing is uploaded: a browser never sends that part of an address to a server. Opening such a link in Pulse shows the program and offers to add it."
- **What does not change**:
  - App Privacy (§1): the same two data types. A shared program is not sent to Pulse nor stored by Pulse: it is the link. The three usage events of the feature (`program-shared`, `program-link-opened`, `program-imported`, `docs/analytics.md`) carry no name, no count and nothing from the program: they are Product Interaction, already declared.
  - No new iOS permission, no new type read from Apple Health, encryption still exempt (§3).
  - Associated Domains (`applinks:pulserecovery.app`) is a capability of the app identifier, not a permission: nothing to answer in App Store Connect. If the archive fails on signing, turn it on for the identifier in the developer account.
  - The privacy policy (`docs/confidentialite/`, French and English) already has its section on shared links, published with the two pages of the site (pull request #376).
