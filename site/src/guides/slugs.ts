import type { Locale } from "@/lib/i18n";

/**
 * Les adresses des guides de chaque langue, sans leur contenu : `proxy.ts` les lit à chaque requête vers /guides/… et
 * /en/guides/…, sans charger le texte des guides. Un test vérifie que ces listes suivent GUIDES_BY_LOCALE.
 */
export const GUIDE_SLUGS: Record<Locale, readonly string[]> = {
  fr: [
    "score-de-recuperation",
    "sommeil-et-musculation",
    "vfc-variabilite-cardiaque",
    "frequence-cardiaque-au-repos",
    "temps-de-recuperation-musculaire",
    "jours-de-repos-musculation",
    "courbatures-entrainement",
    "series-par-muscle-par-semaine",
    "temps-de-repos-entre-series",
    "surcharge-progressive",
  ],
  en: [
    "recovery-score-apple-watch",
    "sleep-and-muscle-growth",
    "apple-watch-hrv",
    "resting-heart-rate-recovery",
    "muscle-recovery-time",
    "rest-days-between-workouts",
    "working-out-while-sore",
    "sets-per-muscle-per-week",
    "rest-between-sets",
    "progressive-overload",
  ],
};
