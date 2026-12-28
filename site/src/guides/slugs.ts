import type { Locale } from "@/lib/i18n";

/**
 * The guide slugs of each language, without their content: `proxy.ts` reads them on every request to /guides/… and
 * /en/guides/…, without loading the guides' text. A test checks that these lists follow GUIDES_BY_LOCALE.
 */
export const GUIDE_SLUGS: Record<Locale, readonly string[]> = {
  fr: [
    "score-de-recuperation",
    "alternative-whoop",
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
    "whoop-alternative",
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
