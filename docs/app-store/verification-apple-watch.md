# Pulse — vérification de l'app Apple Watch

Liste à passer avant d'envoyer la version qui livre l'app montre. Chaque étape a son résultat attendu. Trois parties, dans cet ordre : les simulateurs jumelés (Mathéo), l'iPhone avec la montre simulée (Mathéo), puis une vraie montre (un testeur TestFlight). Aucun simulateur n'a été lancé pour écrire cette liste : rien de ce qui suit n'a été essayé.

Ce que l'app montre fait, en une phrase : elle suit une séance démarrée sur l'iPhone, affiche la série et le repos, valide les séries, mesure la FC et écrit un entraînement dans Apple Santé. Elle ne démarre ni ne termine une séance.

Écarts connus avec la spec (`docs/superpowers/specs/2026-11-25-pulse-v2c-apple-watch-design.md`), voulus :
- Le récap est refermé à « Enregistrer », avant l'arrivée du compte rendu de la montre : la FC se voit donc normalement dans le détail de la séance, pas dans le récap.
- Sur la montre, une valeur proposée est en encre atténuée avec un contour en pointillé, une valeur modifiée est pleine, comme sur l'iPhone. Ce n'est pas une couleur d'accent.
- La montre ne reçoit pas `.state(nil)` après l'état final : elle garde sa fin à l'écran.

## 0. Avant de commencer

### Portail développeur et Xcode Cloud

- [ ] Dans le portail développeur (Certificates, Identifiers & Profiles), l'identifiant `fr.seonay.pulse.watchkitapp` existe, avec la capacité **HealthKit**. Attendu : la signature automatique de la cible `PulseWatch` ne se plaint pas.
- [ ] Un premier build Xcode Cloud réussit, et l'archive contient l'app montre. Attendu : le build part sur TestFlight sans erreur de validation (surveiller `WKRunsIndependentlyOfCompanionApp`, mis à `false` : s'il est refusé, le passer à `true`).
- [ ] `make check-versions` ne dit rien (code de sortie 0) : l'iPhone, les widgets et la montre ont les mêmes versions.

### Jumeler un iPhone 17 et une Apple Watch simulés

1. Xcode › Window › Devices and Simulators › Simulators, bouton `+`.
2. Créer un **iPhone 17** (iOS 26).
3. Cocher « Pair with Apple Watch », choisir une Apple Watch (watchOS 26), créer.
4. Contrôle : la montre apparaît sous l'iPhone. Si le jumelage échoue, supprimer la paire et la refaire.
5. Lancer le schéma **Pulse** sur l'iPhone 17, puis le schéma **PulseWatch** sur la montre jumelée. Garder les deux simulateurs visibles.
6. Mettre le français sur les deux (Réglages › Général › Langue et région).

Rappel : WatchConnectivity entre simulateurs jumelés est un essai, pas une preuve. `isReachable` peut rester faux à tort. Un « injoignable » qui ne bouge pas en simulateur se retente sur une vraie montre (partie 3).

## 1. Simulateurs jumelés

But : voir les écrans de la montre, valider une série, le repos, l'injoignable, la fin, et prendre les captures App Store.

### Raccourci : la démonstration de la montre

Le schéma **PulseWatch** peut démarrer sans iPhone, sur des données de démonstration (Debug seulement). Dans Xcode : Product › Scheme › Edit Scheme › Run › Arguments, ajouter l'argument de lancement `-PulseWatchDemo idle` (aucune séance) ou `-PulseWatchDemo set` (la série 2 à faire ; « Valider » mène au repos). Seul `-PulseWatchDemo` équivaut à `set`. Ce sont les arguments des tests d'interface `PulseWatchUITests`. La FC de 128 qu'on y voit est inventée.

### Pas à pas avec les deux simulateurs jumelés

- [ ] **Sans séance.** Ouvrir Pulse sur la montre, aucune séance sur l'iPhone. Attendu : « Aucune séance en cours » et « Démarre ta séance sur l'iPhone ».
- [ ] **Santé sur la montre.** Au premier lancement : « Pulse lit ta fréquence cardiaque et enregistre ta séance dans Santé. », « Continuer », puis la demande système. Attendu : après acceptation, l'écran d'attente. Après un refus : la montre reste une télécommande, et un texte dit « Sans Santé, la montre ne vibre pas poignet baissé ».
- [ ] **Démarrage.** Sur l'iPhone, onglet Séance › Séance libre, ajouter un exercice avec de l'historique, démarrer. Attendu : la montre ouvre Pulse d'elle-même. `startWatchApp` peut ne pas ouvrir l'app en simulateur : l'ouvrir alors à la main, la série doit apparaître sans autre geste.
- [ ] **Ouverture manuelle.** Fermer l'app montre, la rouvrir pendant la séance. Attendu : elle redemande l'état et affiche la série en cours.
- [ ] **Série à faire.** Attendu : l'exercice, « Série 2 sur 4 » (par exemple), charge et répétitions, « Valider », la durée de la séance. Une valeur proposée est en encre atténuée avec un pointillé ; modifiée, elle est pleine.
- [ ] **Couronne.** Toucher la charge, tourner la couronne. Attendu : cadre visible ; pas de l'incrément de l'exercice, jamais sous 0. Répétitions : pas de 1, de 1 à 100. Exercice chronométré : pas de 5 s, de 5 s à 10 min. En simulateur, la couronne se tourne avec la molette de la souris.
- [ ] **Valeur manquante.** Exercice sans historique. Attendu : « — » dans la case ; « Valider » grisé tant qu'une valeur manque.
- [ ] **Validation.** Toucher « Valider ». Attendu : « Envoi… », puis le repos sur la montre ; sur l'iPhone, la série est cochée avec les valeurs de la montre. Sans réponse en 5 secondes : « Non envoyé », et la série reste à faire.
- [ ] **Repos.** Attendu : « Repos », anneau et temps restant, « Ensuite », la série suivante, −30, « Passer », +30. Chaque bouton agit aussi sur l'iPhone (écran de séance et Live Activity).
- [ ] **Fin du repos.** Laisser finir. Attendu : retour à la série suivante. (La vibration ne se vérifie qu'en partie 3.)
- [ ] **iPhone injoignable.** Couper la liaison (quitter l'app iPhone, ou couper Bluetooth et Wi-Fi). Attendu : « iPhone injoignable » ; « Valider », −30, +30 et « Passer » grisés, l'écran dit pourquoi. Aucune commande n'est mise en file. Le chrono du repos continue depuis sa date de fin. Au retour de la liaison, la montre redemande l'état.
- [ ] **Toutes les séries faites.** Valider la dernière. Attendu : « Toutes les séries sont faites » et « Termine la séance sur l'iPhone ».
- [ ] **Fin.** Sur l'iPhone, « Terminer » puis « Enregistrer ». Attendu : la montre affiche « Séance terminée » quelques secondes, puis l'écran d'attente.
- [ ] **Abandon.** Refaire une séance, « Abandonner » sur l'iPhone. Attendu : la montre quitte la séance, aucun entraînement dans Santé.
- [ ] **Plus grand texte.** Régler la montre sur le plus grand texte. Attendu : rien de coupé, « Valider » atteignable.
- [ ] **VoiceOver sur la montre.** Attendu : annonces « Série validée », « iPhone injoignable » et « Repos terminé » ; valeurs ajustables ; phrases parlées en « kilos » ou « livres », sans abréviation.
- [ ] **Livres.** Passer les unités du profil en livres. Attendu : la montre affiche des livres, la couronne avance au quart de livre, la valeur validée revient en kilos sur l'iPhone.

### Captures App Store de la montre

À prendre ici (Cmd + S dans le simulateur), en français puis en anglais. Écrans et tailles : `docs/app-store/fiche.md`, §5 quater.

- [ ] 3 à 5 captures prêtes : série à faire, valeur sélectionnée, repos, attente.

## 2. iPhone avec la montre simulée

But : vérifier côté iPhone, sur le vrai appareil, tout ce qui ne dépend pas d'une montre. Un build **Debug** sur l'iPhone.

### Où est la montre simulée

Profil › Mes données › **Outils de développement** › **Données (debug)** › section **Apple Watch** › **Montre simulée**. Cet écran n'existe qu'en Debug.

Il montre le dernier état publié par l'iPhone, les boutons de la série (couronne − et +, « Valider »), du repos (−30 s, « Passer », +30 s), « Demander l'état », l'interrupteur « Séance HealthKit en cours » avec « Rapport : écrit » et « Rapport : jeté », et l'interrupteur « Montre injoignable ». Il passe par le chemin du pont WatchConnectivity : seul le transport est remplacé.

### Étapes

- [ ] **Série.** Démarrer une séance, ouvrir « Montre simulée ». Attendu : la série et ses valeurs, « Séries faites 0 / N ». « Valider » coche la série sur l'écran de séance et lance le repos.
- [ ] **Live Activity.** Valider une série depuis la Live Activity, puis la même depuis la montre simulée. Attendu : une seule série cochée.
- [ ] **Commande en retard.** Valider depuis la montre simulée une série déjà validée sur l'iPhone. Attendu : rien de plus ne se passe.
- [ ] **Notification de fin de repos.** Lancer un repos, verrouiller l'iPhone. Attendu : la notification arrive à l'heure, montre simulée ou non (elle reste planifiée, c'est le filet de sécurité).
- [ ] **Changement sur l'iPhone.** Changer la charge de la série sur l'iPhone. Attendu : « Dernier état publié » la reflète.
- [ ] **Passation, la montre a tout mesuré.** Activer « Séance HealthKit en cours » au début de la séance (moins de 5 minutes), terminer, « Enregistrer ». Attendu : l'iPhone n'écrit **pas** d'entraînement. Puis « Rapport : jeté » : l'iPhone écrit alors le sien, avec l'énergie estimée.
- [ ] **Rapport « écrit ».** Même chose avec « Rapport : écrit ». Attendu : l'identifiant envoyé est neuf et Santé ne le connaît pas ; le rattrapage (plus d'une heure après la fin, au lancement ou au passage du jour) ne trouve rien et l'iPhone écrit lui-même.
- [ ] **Arrivée tardive.** Activer « Séance HealthKit en cours » plus de 5 minutes après le début. Attendu : à « Enregistrer », l'iPhone écrit comme avant.
- [ ] **Rattrapage.** Avec une passation de plus d'une heure, relancer l'app. Attendu : un seul entraînement relié à la séance dans Santé, jamais deux.
- [ ] **Montre injoignable.** Activer « Montre injoignable ». Attendu : commandes et demandes refusées ; écran, Live Activity et notification de l'iPhone comme sans montre ; les rapports attendent (« N compte(s) rendu(s) en attente ») et arrivent au retour de la liaison.
- [ ] **FC dans Pulse.** Après « Enregistrer », le récap est déjà fermé quand le rapport arrive. Attendu : la FC moyenne et maximale se voient dans le détail de la séance (lues dans Santé), pas dans le récap ; rien n'est écrit dans la séance synchronisée.
- [ ] **Suppression.** Supprimer une séance dont l'entraînement vient de la montre simulée. Attendu : l'iPhone envoie la suppression à la montre (rien de visible avec la doublure). Le vrai essai est en partie 3.

### Réglages et iPhone sans montre

- [ ] **Sans montre jumelée.** Profil › Paramètres : pas de section « Apple Watch ». Une séance se passe comme avant : écran, Live Activity, notification, entraînement écrit par l'iPhone dans Santé.
- [ ] **Avec une montre jumelée** : la section « Apple Watch » dit « Pulse est installé sur ta montre » ou « Installe Pulse depuis l'app Watch ». L'interrupteur « Ouvrir Pulse sur la montre au début d'une séance » est actif par défaut ; coupé, une séance n'ouvre plus la montre. Une séance saisie après coup n'ouvre jamais la montre.
- [ ] **Séance en cours à la mise à jour.** Installer ce build par-dessus une séance en cours enregistrée par la version précédente. Attendu : la séance reprend sans perte.

## 3. Vraie montre : liste pour le testeur TestFlight

À envoyer à quelqu'un qui a une Apple Watch (watchOS 26), son iPhone, et le build TestFlight de la version. Seule une vraie montre vérifie ces points ; aucune soumission avant son retour (Q2). Pour chaque point, le testeur note : fait ou non, résultat, et ce qu'il a vu en cas d'écart.

- [ ] **Installation.** Pulse apparaît sur la montre (installation automatique, ou app Watch › Pulse). Attendu : Profil › Paramètres › « Apple Watch » dit « Pulse est installé sur ta montre ».
- [ ] **Santé.** Au premier lancement sur la montre : la phrase d'explication, puis la demande (lecture FC et énergie active, écriture des entraînements et de l'énergie). Autoriser.
- [ ] **Ouverture automatique.** Montre au poignet, Pulse fermé sur la montre. Sur l'iPhone, démarrer une séance. Attendu : la montre ouvre Pulse d'elle-même, sur la série à faire. Recommencer avec l'interrupteur coupé : elle ne s'ouvre pas.
- [ ] **Couronne.** Toucher la charge, tourner la couronne, « Valider ». Attendu : un cran par pas de l'exercice, la série cochée sur l'iPhone, le repos sur la montre. Noter si la couronne fait aussi défiler l'écran pendant qu'une valeur est sélectionnée, et si elle rend la main à l'écran quand on la désélectionne.
- [ ] **Vibration poignet baissé.** Lancer un repos, baisser le poignet, laisser l'écran s'éteindre. Attendu : la montre vibre à la fin du repos. C'est le test principal : s'il échoue, le noter en premier.
- [ ] **Double vibration.** À la fin du repos, la notification de l'iPhone est relayée sur la montre. Attendu : une seule vibration, sans bannière de la notification de repos. Deux vibrations ou une bannière : le noter (accepté, mieux deux qu'aucune).
- [ ] **Écran toujours allumé.** Poignet baissé, écran faible. Attendu : version épurée, sans secondes qui défilent ; le repos dit « fin à HH:MM ».
- [ ] **Anneau.** L'anneau du repos se vide sans saccade, lisible en plein soleil et dans le noir, et le texte reste net au plus grand réglage de texte.
- [ ] **FC.** Attendu : la FC s'affiche pendant la série et le repos et bouge pendant la séance. Mal serrée, la montre peut n'avoir aucune mesure : le noter.
- [ ] **Un seul entraînement dans Santé.** Séance complète de 20 minutes ou plus, « Terminer », « Enregistrer ». Attendu : dans Santé, un seul entraînement de musculation pour cette séance, source **Pulse** sur la montre, de l'arrivée de la montre à l'heure de fin, avec FC et énergie. Pas de second entraînement écrit par l'iPhone. Attendre une heure, rouvrir Pulse : toujours un seul.
- [ ] **Sans toucher la montre.** Montre au poignet, séance démarrée sur l'iPhone, toutes les séries validées sur l'iPhone (aucun geste sur la montre), « Terminer », « Enregistrer ». Attendu : dans Santé, un seul entraînement pour cette séance, source **Pulse** sur la montre ; aucun écrit par l'iPhone. Attendre une heure, rouvrir Pulse : toujours un seul.
- [ ] **Montre ouverte en arrière-plan.** Pulse fermé sur la montre, poignet baissé, écran éteint. Démarrer une séance sur l'iPhone, ne pas lever le poignet pendant deux minutes. Attendu : en levant le poignet, Pulse est ouvert sur la série et la FC s'affiche déjà ; l'app n'a pas été suspendue avant de commencer sa séance HealthKit (l'icône d'entraînement en cours apparaît en haut du cadran). Si la FC n'apparaît qu'au lever du poignet, le noter.
- [ ] **FC dans Pulse.** Ouvrir le détail de la séance passée. Attendu : « FC moyenne … · max … », égales à celles de Santé.
- [ ] **Arrivée tardive.** Démarrer la séance sur l'iPhone, n'ouvrir la montre que plus de 5 minutes après. Attendu : la montre affiche la FC ; à la fin, l'iPhone écrit l'entraînement, la montre n'en écrit pas, un seul entraînement dans Santé.
- [ ] **Abandon et FC.** Démarrer, une minute de FC, « Abandonner » sur l'iPhone. Attendu : aucun entraînement dans Santé. Noter si des échantillons de FC sans entraînement y restent : possible, accepté (la documentation d'Apple ne dit pas qu'ils disparaissent) et dit dans la politique de confidentialité.
- [ ] **Suppression depuis l'iPhone.** Supprimer dans Pulse une séance dont l'entraînement vient de la montre. Attendu : l'entraînement disparaît de Santé, montre à portée (la suppression part vers la montre) ; montre éteinte ou loin, il disparaît à son retour ; montre verrouillée, quand on la déverrouille et rouvre Pulse. Point à vérifier en premier : noter aussi si l'iPhone suffisait sans la montre.
- [ ] **Effacement total.** Profil › Mes données › « Tout supprimer », en effaçant aussi ce que Pulse a écrit dans Santé. Attendu : ce que l'iPhone a écrit disparaît ; l'iPhone demande à la montre de supprimer les entraînements qu'elle a écrits, qui disparaissent montre à portée, ou à son retour. Recommencer montre verrouillée (au chargeur) : ils disparaissent quand on la déverrouille et rouvre Pulse. S'il en reste, les supprimer à la main dans l'app Santé et le noter.
- [ ] **Santé refusée sur la montre.** Retirer l'accès (Santé › Partage › Apps › Pulse), refaire une séance. Attendu : télécommande seulement, pas de FC, le texte « Sans Santé, la montre ne vibre pas poignet baissé » ; poignet baissé, la notification de l'iPhone prend le relais.
- [ ] **Relance de l'app montre.** Forcer la fermeture de l'app montre pendant une séance, la rouvrir. Attendu : elle reprend sa séance HealthKit et redemande l'état.
- [ ] **Séance oubliée.** Laisser une séance 3 heures sans action. Attendu : la montre affiche « Séance en attente sur l'iPhone » et arrête sa séance HealthKit.
- [ ] **Batterie sur une heure.** Montre chargée à 100 %, séance d'une heure avec des repos de 2 minutes. Noter le pourcentage perdu, et comparer avec une heure d'entraînement de musculation natif le même jour. Un écart de plus de moitié est un défaut.

## 4. Après le retour

- [ ] Parties 1 et 2 passées, sans écart ouvert.
- [ ] Partie 3 renvoyée par le testeur, écarts notés dans les issues.
- [ ] Captures Apple Watch chargées, description et notes de revue collées (`docs/app-store/fiche.md`, §5 quater), politique de confidentialité fusionnée avec la version.
- [ ] Aucune soumission avant le retour du testeur.
