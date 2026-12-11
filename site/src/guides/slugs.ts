import type { Locale } from "@/lib/i18n";

/**
 * Les adresses des guides de chaque langue, sans leur contenu : `proxy.ts` les lit à chaque requête vers /guides/… et
 * /en/guides/…, sans charger le texte des guides. Un test vérifie que ces listes suivent GUIDES_BY_LOCALE.
 */
export const GUIDE_SLUGS: Record<Locale, readonly string[]> = {
  fr: [
    "sommeil-et-musculation",
    "vfc-variabilite-cardiaque",
    "frequence-cardiaque-au-repos",
    "jours-de-repos-musculation",
    "courbatures-entrainement",
    "series-par-muscle-par-semaine",
    "surcharge-progressive",
  ],
  en: [
    "sleep-and-muscle-growth",
    "apple-watch-hrv",
    "resting-heart-rate-recovery",
    "rest-days-between-workouts",
    "working-out-while-sore",
    "sets-per-muscle-per-week",
    "progressive-overload",
  ],
};
