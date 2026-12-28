import type { Locale } from "@/lib/i18n";

/**
 * The sections' interface texts (titles, links, labels), in both languages. Long data has its own
 * file (features-data, faq-data, numbers-data). The English reuses the words of the English App Store listing
 * (docs/app-store/fiche.md, §5 bis) and of the app in English; nothing here promises more than the published build.
 */
const FR = {
  nav: {
    label: "Navigation principale",
    skip: "Aller au contenu",
    open: "Menu",
    close: "Fermer",
    links: [
      { href: "#score", label: "Le score" },
      { href: "#fonctionnalites", label: "Fonctionnalités" },
      { href: "#confidentialite", label: "Confidentialité" },
      { href: "#faq", label: "FAQ" },
      // A separate page: the link does not take the anchors' prefix.
      { href: "/guides", label: "Guides" },
    ],
  },
  /** The link to the page's other version, written in the destination language. */
  otherLanguage: { locale: "en" as Locale, label: "English", short: "EN" },
  badge: {
    label: "Télécharger Pulse dans l'App Store",
    soon: "Bientôt sur l'App Store",
  },
  hero: {
    available: "Disponible sur iPhone",
    soon: "Bientôt sur iPhone",
    title: ["Ta nuit décide", "de ta séance."],
    lead: "Un score de récupération chaque matin, des séances de muscu guidées et tes compléments au même endroit.",
    scoreLink: "Voir comment marche le score ↓",
    bullets: ["Gratuit", "Sans compte", "Tes données Santé restent sur ton iPhone"],
    statsAlt:
      "L'écran Statistiques de Pulse, onglet Biométrie : fréquence cardiaque au repos de 68 bpm, sommeil moyen de 6 h 25 et récupération moyenne de 79.",
    planningAlt:
      "L'écran Planning de Pulse : la semaine du 16 novembre, jour par jour, avec la séance prévue chaque jour.",
  },
  simulator: {
    eyebrow: "Le score, en direct",
    title: "Règle ta nuit. Regarde ta séance changer.",
    intro:
      "Chaque matin, Pulse compare ton sommeil, ta variabilité cardiaque et ta fréquence cardiaque au repos à ta normale. Bouge les curseurs : le score sur 100 se recalcule et la séance du jour s'ajuste.",
    controls: "Ta nuit et ton matin",
    sleep: "Sommeil",
    deepHint: (percent: number) => `Sommeil profond fixé à ${percent} % de la nuit.`,
    sleepGoalMark: "cible 8 h",
    hrv: "Variabilité cardiaque",
    hrvHint: "Ta VFC du matin, par rapport à ta normale.",
    rhr: "Fréquence cardiaque au repos",
    rhrHint: "Ta FC au repos du matin, par rapport à ta normale.",
    normalMark: "ta normale",
    note: "Simulation avec les mêmes formules que l'app. Dans Pulse, tes valeurs sont comparées à ta propre ligne de base.",
    recovery: "Récupération",
    outOf100: "sur 100",
    factors: { sleep: "Sommeil", hrv: "Variabilité", restingHeartRate: "FC repos" },
    shareOfScore: (percent: number) => `${percent} % du score`,
    sample: "Séance d'exemple : Push",
    replaced: "remplacée",
    sets: (count: number) => `${count} séries`,
    setsOfReps: (sets: number, reps: number) => `${sets} séries de ${reps} répétitions`,
    rest: "repos",
    changes: "Ce que Pulse change",
    noChange: "Rien : la séance reste telle que prévue.",
    announce: (score: number, category: string) => `Récupération ${score} sur 100, ${category.toLowerCase()}.`,
    unchanged: "Séance sans changement.",
  },
  features: {
    eyebrow: "Fonctionnalités",
    title: "Du réveil à la dernière série.",
    intro:
      "Le score du matin décide, le reste suit : ta nuit en détail, ta soirée, ta séance, ta course, ton programme, tes statistiques, tes compléments et tes widgets.",
    /** Nothing to add in French: the screens are in the page's language. */
    screensNote: null as string | null,
    /** The same note once the English captures are in place: only the drawn screens remain in French. */
    drawnScreensNote: null as string | null,
    sheetEyebrow: "Planche contact",
    sheetTitle: "Toute la pellicule.",
    sheetIntro: "Cinq écrans de l'app, posés sur la table lumineuse.",
    sheetTouch: "Fais glisser la bande pour tout voir.",
    sheetHover: "Survole une vue pour la regarder à la loupe.",
    sheetLabel: "Planche contact : cinq écrans de Pulse",
    frames: {
      workout: "Le récap d'une séance Push : durée, séries, volume, record et muscles sollicités.",
      planning: "Le planning de la semaine : la séance prévue chaque jour.",
      stats: "Les statistiques de biométrie sur 90 jours : FC au repos, sommeil moyen et récupération moyenne.",
      profile: "Le profil : séances, score du matin, poids et records.",
    },
  },
  privacy: {
    eyebrow: "Confidentialité",
    title: "Ta nuit reste sur ton iPhone.",
    intro: "Pas de compte à créer, pas de publicité, et aucun serveur ne reçoit tes données de santé.",
    policyLink: "Lire la politique de confidentialité ↗",
    route: [
      {
        id: "iphone",
        where: "Sur ton iPhone",
        title: "Apple Santé",
        body: "Ton sommeil, ta variabilité cardiaque et ta fréquence cardiaque au repos sont lus sur ton iPhone. Pulse ne les écrit jamais dans iCloud. Tes photos de corps restent aussi sur ton iPhone, hors sauvegarde, derrière Face ID.",
      },
      {
        id: "icloud",
        where: "Dans ton iCloud privé",
        title: "Ce que tu saisis",
        body: "Tes séances et leurs photos, tes courses et leur tracé, tes compléments, ton journal du soir et les scores que Pulse calcule se synchronisent dans ton iCloud privé, auquel personne d'autre n'a accès.",
      },
      {
        id: "serveur",
        where: "Chez nous",
        title: "Un serveur pour tes données",
        body: "Il n'y en a pas. Le seul envoi au développeur est une mesure d'audience anonyme (les écrans ouverts et les fonctions utilisées, jamais tes données de santé ni aucun identifiant), que tu peux couper dans les Paramètres. Rien ne part vers un tiers.",
        none: true,
      },
      {
        id: "export",
        where: "Quand tu veux",
        title: "Tout emporter, ou tout effacer",
        body: "Tu exportes tes données en JSON ou CSV, une course en GPX, ou tu supprimes tout, directement depuis l'app.",
      },
    ],
  },
  numbers: {
    eyebrow: "Les chiffres",
    title: "Pulse en cinq chiffres.",
    intro: "Chacun se vérifie dans le code de l'app ou dans sa fiche App Store. Aucun n'est arrondi pour faire joli.",
  },
  faq: {
    eyebrow: "Questions fréquentes",
    title: "Tu te demandes peut-être.",
    intro: "Les réponses courtes. Le reste est dans l'assistance.",
    supportLink: "Toute l'assistance ↗",
  },
  finalCta: {
    iconAlt: "L'icône de Pulse : un tracé de pouls en points de trame, et un point rouge.",
    title: "Demain matin, laisse ta nuit décider.",
    lead: "Gratuit, sans compte, et tes données Santé restent sur ton iPhone.",
  },
  footer: {
    label: "Pied de page",
    signature: "Pulse par Seonay Studio ↗",
    disclaimer:
      "Pulse n'est pas un dispositif médical. Le score et les ajustements sont des repères d'entraînement, pas un avis médical.",
    product: "Produit",
    legal: "Légal",
    contact: "Contact",
    legalNotice: "Mentions légales",
    privacyPolicy: "Politique de confidentialité ↗",
    support: "Assistance ↗",
    copyright: "© 2026 Pulse Recovery par Seonay Studio",
  },
};

export type SiteCopy = typeof FR;

const EN: SiteCopy = {
  nav: {
    label: "Main navigation",
    skip: "Skip to content",
    open: "Menu",
    close: "Close",
    links: [
      { href: "#score", label: "The score" },
      { href: "#fonctionnalites", label: "Features" },
      { href: "#confidentialite", label: "Privacy" },
      { href: "#faq", label: "FAQ" },
      { href: "/en/guides", label: "Guides" },
    ],
  },
  otherLanguage: { locale: "fr", label: "Français", short: "FR" },
  badge: {
    label: "Download Pulse on the App Store",
    soon: "Coming soon to the App Store",
  },
  hero: {
    available: "Available on iPhone",
    soon: "Coming soon to iPhone",
    title: ["Your night decides", "your workout."],
    lead: "A recovery score every morning, guided strength workouts and your supplements in one place.",
    scoreLink: "See how the score works ↓",
    bullets: ["Free", "No account", "Your Health data stays on your iPhone"],
    statsAlt:
      "Pulse's Stats screen, Biometrics tab: resting heart rate of 68 bpm, average sleep of 6 h 25 min and average recovery of 79.",
    planningAlt:
      "Pulse's Planning screen: the week of 16 November, day by day, with the workout planned for each day.",
  },
  simulator: {
    eyebrow: "The score, live",
    title: "Set your night. Watch your workout change.",
    intro:
      "Every morning, Pulse compares your sleep, heart rate variability and resting heart rate with your normal. Move the sliders: the score out of 100 recalculates and today's workout adjusts.",
    controls: "Your night and your morning",
    sleep: "Sleep",
    deepHint: (percent: number) => `Deep sleep set at ${percent}% of the night.`,
    sleepGoalMark: "goal 8 h",
    hrv: "Heart rate variability",
    hrvHint: "Your morning HRV, compared with your normal.",
    rhr: "Resting heart rate",
    rhrHint: "Your morning resting heart rate, compared with your normal.",
    normalMark: "your normal",
    note: "A simulation with the same formulas as the app. In Pulse, your values are compared with your own baseline.",
    recovery: "Recovery",
    outOf100: "out of 100",
    factors: { sleep: "Sleep", hrv: "Variability", restingHeartRate: "Resting HR" },
    shareOfScore: (percent: number) => `${percent}% of the score`,
    sample: "Sample workout: Push",
    replaced: "replaced",
    sets: (count: number) => `${count} sets`,
    setsOfReps: (sets: number, reps: number) => `${sets} sets of ${reps} reps`,
    rest: "rest",
    changes: "What Pulse changes",
    noChange: "Nothing: the workout stays as planned.",
    announce: (score: number, category: string) => `Recovery ${score} out of 100, ${category.toLowerCase()}.`,
    unchanged: "Workout unchanged.",
  },
  features: {
    eyebrow: "Features",
    title: "From wake-up to the last set.",
    intro:
      "The morning score decides, the rest follows: your night in detail, your evening, your workout, your run, your program, your stats, your supplements and your widgets.",
    screensNote: "The screens here show the app in French. Pulse is in English too.",
    drawnScreensNote: "The drawn screens show the app in French. Pulse is in English too.",
    sheetEyebrow: "Contact sheet",
    sheetTitle: "The whole roll.",
    sheetIntro: "Five screens of the app, laid out on the light table.",
    sheetTouch: "Drag the strip to see them all.",
    sheetHover: "Hover over a frame to see it under the loupe.",
    sheetLabel: "Contact sheet: five Pulse screens",
    frames: {
      workout: "The recap of a Push workout: duration, sets, volume, PR and muscles worked.",
      planning: "The week's planning: the workout planned for each day.",
      stats: "Biometrics stats over 90 days: resting heart rate, average sleep and average recovery.",
      profile: "The profile: workouts, morning score, weight and PRs.",
    },
  },
  privacy: {
    eyebrow: "Privacy",
    title: "Your night stays on your iPhone.",
    intro: "No account to create, no ads, and no server ever receives your health data.",
    policyLink: "Read the privacy policy ↗",
    route: [
      {
        id: "iphone",
        where: "On your iPhone",
        title: "Apple Health",
        body: "Your sleep, heart rate variability and resting heart rate are read on your iPhone. Pulse never writes them to iCloud. Your body photos stay on your iPhone too, out of the backup, behind Face ID.",
      },
      {
        id: "icloud",
        where: "In your private iCloud",
        title: "What you enter",
        body: "Your workouts and their photos, your runs and their routes, your supplements, your evening journal and the scores Pulse calculates sync to your private iCloud, which no one else can access.",
      },
      {
        id: "serveur",
        where: "With us",
        title: "A server for your data",
        body: "There isn't one. The only thing the app sends to the developer is anonymous audience measurement (the screens opened and the features used, never your health data or any identifier), which you can turn off in Settings. Nothing goes to anyone else.",
        none: true,
      },
      {
        id: "export",
        where: "Whenever you want",
        title: "Take it all, or erase it all",
        body: "Export your data as JSON or CSV, a run as GPX, or delete everything, right from the app.",
      },
    ],
  },
  numbers: {
    eyebrow: "The numbers",
    title: "Pulse in five numbers.",
    intro: "Each one can be checked in the app's code or on its App Store page. None is rounded to look good.",
  },
  faq: {
    eyebrow: "Frequently asked questions",
    title: "You might be wondering.",
    intro: "The short answers. The rest is on the support page.",
    supportLink: "The full support page ↗",
  },
  finalCta: {
    iconAlt: "The Pulse icon: a pulse trace in halftone dots, and a red dot.",
    title: "Tomorrow morning, let your night decide.",
    lead: "Free, no account, and your Health data stays on your iPhone.",
  },
  footer: {
    label: "Footer",
    signature: "Pulse by Seonay Studio ↗",
    disclaimer:
      "Pulse is not a medical device. The score and adjustments are training guidance, not medical advice.",
    product: "Product",
    legal: "Legal",
    contact: "Contact",
    legalNotice: "Legal notice",
    privacyPolicy: "Privacy policy ↗",
    support: "Support ↗",
    copyright: "© 2026 Pulse Recovery by Seonay Studio",
  },
};

export const COPY: Record<Locale, SiteCopy> = { fr: FR, en: EN };

/** The URL of a menu link: a home page anchor takes `anchorBase` (« / » outside the home page), a page does not. */
export function linkHref(anchorBase: string, href: string): string {
  return href.startsWith("/") ? href : `${anchorBase}${href}`;
}
