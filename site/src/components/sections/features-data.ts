/**
 * The nine features: the six of the spec (§6.3, point 4), with the Nuit
 * screen after the score and the GPS run after the session (version 1.0.3),
 * the evening journal after the night (version 1.0.5), and the rest of the
 * news of 1.0.4, 1.0.5 and 1.0.6 (pounds, guided intervals). Every line is a short rewrite of the App Store
 * description (docs/app-store/fiche.md, §5): nothing here may promise more than the
 * published build does.
 *
 * Chaque fonctionnalité tient en une accroche courte suivie de quelques puces, au tutoiement, sans superlatif ; le
 * français et l'anglais disent la même chose, puce pour puce.
 */
import type { Locale } from "@/lib/i18n";
import type { ScreenName } from "@/lib/screens";

export type Feature = {
  id: string;
  index: string;
  /** Monospace caption above the title, like the legend of a print. */
  eyebrow: string;
  title: string;
  /** L'accroche : une phrase, ce que la fonctionnalité fait pour toi. */
  lead: string;
  /** Le détail, une puce par idée. */
  points: string[];
  /** A raw capture of public/screens (src/lib/screens.ts), or null when the visual is drawn in HTML and CSS. */
  screen: ScreenName | null;
  /** What the visual shows, for the image's alternative text. */
  alt: string;
};

/** Tout le texte d'une fonctionnalité, l'accroche puis les puces. */
export const featureText = (feature: Feature): string => [feature.lead, ...feature.points].join(" ");

/**
 * The one alternative text of public/screens/today.jpg, shared by the hero, the
 * contact sheet and the feature list: the score is an estimate, and the screen
 * names what is missing.
 */
export const TODAY_SCREEN_ALT =
  "L'écran Aujourd'hui de Pulse : un score de récupération de 58 sur 100, en fatigue modérée, estimé. Sous le score, ce qui manque : pas de donnée de sommeil ni de FC repos cette nuit, et la ligne de base de variabilité en cours.";

export const FEATURES: Feature[] = [
  {
    id: "score",
    index: "01",
    eyebrow: "Récupération",
    title: "Ton score, chaque matin.",
    lead: "Pulse compare ta nuit à ta propre ligne de base.",
    points: [
      "Ton sommeil, ta variabilité cardiaque et ta fréquence cardiaque au repos, lus dans Apple Santé.",
      "Tu vois ce qui explique le score, et ce qui manque quand une mesure est absente.",
      "Pas de montre ? Un check-in de trois questions prend le relais.",
    ],
    screen: "today",
    alt: TODAY_SCREEN_ALT,
  },
  {
    id: "nuit",
    index: "02",
    eyebrow: "Sommeil",
    title: "Ta nuit, phase par phase.",
    lead: "L'écran Nuit détaille chaque phase de ton sommeil.",
    points: [
      "Ton hypnogramme et ta répartition entre profond, paradoxal, léger et éveil, à côté de ta moyenne.",
      "Tu passes d'une nuit à l'autre, et tes statistiques empilent chaque nuit par phase.",
      "Choisis ton objectif de sommeil : Pulse en déduit ton heure de coucher et peut te la rappeler.",
    ],
    screen: null,
    alt: "Dessin de l'écran Nuit : la nuit du 23 au 24 novembre, 7 h 12 endormi, de 23:10 à 06:50 avec 2 réveils. L'hypnogramme alterne les phases, puis la répartition : profond 1 h 25, léger 4 h 02, paradoxal 1 h 45, éveil 28 min.",
  },
  {
    id: "journal",
    index: "03",
    eyebrow: "Journal du soir",
    title: "Ce qui pèse sur tes nuits.",
    lead: "Note ta soirée en un toucher, et vois ce qui pèse vraiment sur ta récupération.",
    points: [
      "Sur l'accueil, la carte Hier soir : alcool, stress, repas tardif, écrans, sieste, courbatures, ou rien de particulier, avec un mot si tu veux.",
      "Le Carnet reprend chaque journée avec ton score, tes séances et ta soirée.",
      "Après dix soirées avec un même tag, Pulse compare tes lendemains.",
      "Ton score, lui, ne change pas.",
    ],
    screen: null,
    alt: "Dessin de l'écran Carnet. Ce qui pèse sur ta récup : après 8 soirées avec de l'alcool, une VFC 14 % plus basse et un sommeil 6 % plus court le lendemain en moyenne ; les écrans tard, un sommeil 9 % plus court ; une grosse séance détectée, peu d'effet visible. Puis jour par jour : lundi 30 novembre, score 58 en fatigue modérée, une séance Push et une soirée de stress ; dimanche 29 novembre, score 81, une course et une soirée alcool et écrans tard.",
  },
  {
    id: "seance",
    index: "04",
    eyebrow: "Musculation",
    title: "Chaque série compte.",
    lead: "Ta séance se suit en direct, en kilos ou en livres.",
    points: [
      "Chrono de repos, séries, records et récap, avec jusqu'à six photos par séance.",
      "Une séance libre, une séance passée à saisir, ou ton historique importé depuis Hevy.",
      "Une cible marque chaque série qui atteint l'objectif du jour, et Pulse repère un exercice qui plafonne.",
      "Ta séance se partage en story en une touche.",
    ],
    screen: "workout",
    alt: "Le récap d'une séance Push dans Pulse : 1 h 15, 13 séries, 6 280 kg, un record, et les muscles sollicités sur la silhouette.",
  },
  {
    id: "course",
    index: "05",
    eyebrow: "Course GPS",
    title: "Cours, téléphone en poche.",
    lead: "Lance ta course depuis Pulse et suis-la en direct.",
    points: [
      "Temps, distance et allure, une annonce vocale à chaque kilomètre, et la course sur l'écran verrouillé.",
      "Le fractionné guidé t'emmène de l'échauffement au retour au calme, avec une annonce vocale à chaque bloc.",
      "Le récap montre ton tracé et tes temps au kilomètre, et ton tracé s'exporte en GPX.",
      "La course part dans Apple Santé avec son parcours et compte dans ta charge.",
    ],
    screen: null,
    alt: "Dessin de l'écran Course : footing facile avec un objectif de 30 minutes, 24:13 de course, 4,38 km, une allure de 5'31\" au kilomètre en cours et 5'32\" en moyenne, l'objectif atteint à 81 %, les annonces vocales activées, et les boutons Pause et Terminer.",
  },
  {
    id: "programme",
    index: "06",
    eyebrow: "Programme",
    title: "Un programme à ta mesure.",
    lead: "Adapté à ton niveau, ton matériel et tes douleurs ou limitations.",
    points: [
      "Pulse ajuste la séance du jour selon ta récupération.",
      "Les charges n'augmentent que les jours où elle est normale ou optimale.",
      "Après plus de quatre semaines d'arrêt, ta reprise repart plus léger.",
    ],
    screen: "planning",
    alt: "L'écran Planning de Pulse : la semaine du 16 novembre, avec la séance prévue chaque jour (Push, Pull, Legs).",
  },
  {
    id: "stats",
    index: "07",
    eyebrow: "Planning et statistiques",
    title: "Tes tendances, sans bruit.",
    lead: "Ta charge d'entraînement et ta forme, sur la durée.",
    points: [
      "Ta charge sur 28 jours, tes courbes de variabilité et de fréquence cardiaque, tes muscles travaillés et ton assiduité.",
      "Tes records gardent ta meilleure charge à 1, 3, 5, 8, 10 et 12 répétitions, et l'onglet Séances montre tes zones de répétitions et ton RPE moyen.",
      "Tes courses et sorties à vélo d'Apple Santé comptent dans ta charge.",
      "Avec une Apple Watch, ton âge de forme compare ta VO2 max à celle des gens de chaque âge : un repère d'entraînement, pas un avis médical.",
    ],
    screen: "stats",
    alt: "L'écran Statistiques de Pulse, onglet Biométrie : fréquence cardiaque au repos de 68 bpm, sommeil moyen de 6 h 25 et récupération moyenne de 79.",
  },
  {
    id: "complements",
    index: "08",
    eyebrow: "Compléments",
    title: "Coché en une touche.",
    lead: "Suis tes prises de vitamine D, de magnésium, de caféine et de protéines.",
    points: ["Ton stock et ta régularité, avec des rappels.", "Pulse ne conseille jamais de dose."],
    screen: null,
    alt: "Dessin de l'écran Compléments : 2 sur 4 pris aujourd'hui, la prochaine prise avec le bouton Pris, les prises cochées du matin, autour de la séance et du soir, et la régularité sur 30 jours.",
  },
  {
    id: "widgets",
    index: "09",
    eyebrow: "Widgets et Live Activity",
    title: "Sans ouvrir l'app.",
    lead: "Ton score et ta séance du jour, sur l'écran d'accueil et l'écran verrouillé.",
    points: [
      "Ta séance ou ta course en cours en Live Activity, où tu valides tes séries.",
      "Demande ton score à Siri.",
      "Lance ta séance et ta course d'un raccourci.",
    ],
    screen: null,
    alt: "Dessin d'un écran verrouillé : le widget du score de récupération, celui de la séance du jour, et la Live Activity d'une séance en cours pendant un repos.",
  },
];

/**
 * Les textes alternatifs anglais décrivent l'écran tel qu'il est. Une capture encore française le dit à l'affichage
 * (`capture`, src/lib/screens.ts : « …, shown in French: … ») ; les écrans dessinés, eux, restent en français et le
 * disent dans leur texte.
 */
export const TODAY_SCREEN_ALT_EN =
  "Pulse's Today screen: a recovery score of 58 out of 100, moderate fatigue, estimated. Under the score, what's missing: no sleep or resting heart rate data for last night, and the variability baseline still building.";

/**
 * Les neuf mêmes fonctionnalités en anglais, mêmes identifiants et même ordre : une réécriture courte de la
 * description anglaise de la fiche (docs/app-store/fiche.md, §5 bis), avec ses mots (workout, PRs, baseline…).
 */
export const FEATURES_EN: Feature[] = [
  {
    id: "score",
    index: "01",
    eyebrow: "Recovery",
    title: "Your score, every morning.",
    lead: "Pulse compares your night with your own baseline.",
    points: [
      "Your sleep, heart rate variability and resting heart rate, read from Apple Health.",
      "You see what explains the score, and what's missing when a measurement is absent.",
      "No watch? A three-question check-in takes over.",
    ],
    screen: "today",
    alt: TODAY_SCREEN_ALT_EN,
  },
  {
    id: "nuit",
    index: "02",
    eyebrow: "Sleep",
    title: "Your night, stage by stage.",
    lead: "The Night screen breaks down each stage of your sleep.",
    points: [
      "Your hypnogram and how your night splits between deep, REM, core and awake, next to your average.",
      "Move from one night to the next, and your stats stack every night by stage.",
      "Pick your sleep goal: Pulse works out your bedtime and can remind you.",
    ],
    screen: null,
    alt: "Drawing of the Night screen, shown in French: the night of 23 to 24 November, 7 h 12 min asleep, from 23:10 to 06:50 with 2 awakenings. The hypnogram alternates the stages, then the breakdown: deep 1 h 25 min, core 4 h 02 min, REM 1 h 45 min, awake 28 min.",
  },
  {
    id: "journal",
    index: "03",
    eyebrow: "Evening journal",
    title: "What weighs on your nights.",
    lead: "Log your evening in one tap, and see what really weighs on your recovery.",
    points: [
      "On Today, the Last night card: alcohol, stress, late meal, screens, nap, soreness, or nothing special, with a note if you like.",
      "The Log brings back each day with your score, your workouts and your evening.",
      "After ten evenings with the same tag, Pulse compares the mornings after.",
      "Your score itself doesn't change.",
    ],
    screen: null,
    alt: "Drawing of the Log screen, shown in French. What weighs on your recovery: after 8 evenings with alcohol, HRV 14% lower and sleep 6% shorter the next day on average; late screens, sleep 9% shorter; a big workout, detected, little visible effect. Then day by day: Monday 30 November, score 58, moderate fatigue, a Push workout and a stressful evening; Sunday 29 November, score 81, a run and an evening with alcohol and late screens.",
  },
  {
    id: "seance",
    index: "04",
    eyebrow: "Strength",
    title: "Every set counts.",
    lead: "Follow your workout live, in kilograms or pounds.",
    points: [
      "Rest timer, sets, PRs and recap, with up to six photos per workout.",
      "A free workout, a past workout to log, or your history imported from Hevy.",
      "A target marks each set that hits the day's goal, and Pulse spots an exercise that has stalled.",
      "Your workout shares as a story in one tap.",
    ],
    screen: "workout",
    alt: "The recap of a Push workout in Pulse: 1 h 15 min, 13 sets, 6,280 kg, one PR, and the muscles worked on the body map.",
  },
  {
    id: "course",
    index: "05",
    eyebrow: "GPS runs",
    title: "Run, phone in your pocket.",
    lead: "Start your run from Pulse and follow it live.",
    points: [
      "Time, distance and pace, voice announcements along the way, and the run on your Lock Screen.",
      "Guided intervals take you from warm-up to cool-down, with a voice cue at each block.",
      "The recap shows your route and your splits, and your route exports as GPX.",
      "The run goes to Apple Health with its route and counts toward your load.",
    ],
    screen: null,
    alt: "Drawing of the Run screen, shown in French: an easy run with a 30-minute goal, 24:13 of running, 4.38 km, a pace of 5'31\" per kilometre for the current kilometre and 5'32\" on average, the goal 81% done, voice announcements on, and the Pause and Finish buttons.",
  },
  {
    id: "programme",
    index: "06",
    eyebrow: "Program",
    title: "A program that fits you.",
    lead: "Fitted to your level, your equipment and your pain or limitations.",
    points: [
      "Pulse adjusts today's workout to your recovery.",
      "The weights only go up on days when it's normal or optimal.",
      "After more than four weeks off, you start back lighter.",
    ],
    screen: "planning",
    alt: "Pulse's Planning screen: the week of 16 November, with the workout planned for each day (Push, Pull, Legs).",
  },
  {
    id: "stats",
    index: "07",
    eyebrow: "Planning and stats",
    title: "Your trends, without the noise.",
    lead: "Your training load and your fitness, over time.",
    points: [
      "Your load over 28 days, your HRV and heart rate trends, the muscles you worked and your consistency.",
      "Your PRs keep your best weight at 1, 3, 5, 8, 10 and 12 reps, and the Workouts tab shows your rep ranges and your average RPE.",
      "Your runs and rides from Apple Health count toward your load.",
      "With an Apple Watch, your fitness age compares your VO2 max with people of each age: a training benchmark, not medical advice.",
    ],
    screen: "stats",
    alt: "Pulse's Stats screen, Biometrics tab: resting heart rate of 68 bpm, average sleep of 6 h 25 min and average recovery of 79.",
  },
  {
    id: "complements",
    index: "08",
    eyebrow: "Supplements",
    title: "Checked off in one tap.",
    lead: "Track your vitamin D, magnesium, caffeine and protein.",
    points: ["Your stock and your consistency, with reminders.", "Pulse never recommends a dose."],
    screen: null,
    alt: "Drawing of the Supplements screen, shown in French: 2 of 4 taken today, the next intake with its Taken button, the intakes checked off for the morning, around the workout and the evening, and consistency over 30 days.",
  },
  {
    id: "widgets",
    index: "09",
    eyebrow: "Widgets and Live Activity",
    title: "Without opening the app.",
    lead: "Your score and today's workout, on the Home Screen and Lock Screen.",
    points: [
      "Your ongoing workout or run as a Live Activity, where you check off your sets.",
      "Ask Siri for your score.",
      "Start your workout and your run with a shortcut.",
    ],
    screen: null,
    alt: "Drawing of a Lock Screen, shown in French: the recovery score widget, today's workout widget, and the Live Activity of a workout in progress during a rest.",
  },
];

const FEATURES_BY_LOCALE: Record<Locale, Feature[]> = { fr: FEATURES, en: FEATURES_EN };

export const featuresFor = (locale: Locale): Feature[] => FEATURES_BY_LOCALE[locale];

export const todayScreenAlt = (locale: Locale): string => (locale === "en" ? TODAY_SCREEN_ALT_EN : TODAY_SCREEN_ALT);
