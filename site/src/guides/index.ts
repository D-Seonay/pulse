import type { Locale } from "@/lib/i18n";
import { alternativeWhoop } from "./alternative-whoop";
import { courbatures } from "./courbatures-entrainement";
import { hrvEn } from "./en/apple-watch-hrv";
import { recoveryTimeEn } from "./en/muscle-recovery-time";
import { recoveryScoreEn } from "./en/recovery-score-apple-watch";
import { restBetweenSetsEn } from "./en/rest-between-sets";
import { progressiveOverloadEn } from "./en/progressive-overload";
import { restDaysEn } from "./en/rest-days-between-workouts";
import { restingHeartRateEn } from "./en/resting-heart-rate-recovery";
import { setsPerMuscleEn } from "./en/sets-per-muscle-per-week";
import { sleepEn } from "./en/sleep-and-muscle-growth";
import { whoopAlternativeEn } from "./en/whoop-alternative";
import { sorenessEn } from "./en/working-out-while-sore";
import { fcRepos } from "./frequence-cardiaque-au-repos";
import { joursDeRepos } from "./jours-de-repos-musculation";
import { scoreRecuperation } from "./score-de-recuperation";
import { seriesParMuscle } from "./series-par-muscle-par-semaine";
import { sommeil } from "./sommeil-et-musculation";
import { surchargeProgressive } from "./surcharge-progressive";
import { tempsRecuperation } from "./temps-de-recuperation-musculaire";
import { reposEntreSeries } from "./temps-de-repos-entre-series";
import type { Guide, GuideKey } from "./types";
import { vfc } from "./vfc-variabilite-cardiaque";

export type { Guide, GuideKey } from "./types";

/**
 * The guides of each language, in the order of their page: recovery first, then training. Each French guide
 * has its English version, with the same key: a test checks it.
 */
export const GUIDES_BY_LOCALE: Record<Locale, readonly Guide[]> = {
  fr: [
    scoreRecuperation,
    alternativeWhoop,
    sommeil,
    vfc,
    fcRepos,
    tempsRecuperation,
    joursDeRepos,
    courbatures,
    seriesParMuscle,
    reposEntreSeries,
    surchargeProgressive,
  ],
  en: [
    recoveryScoreEn,
    whoopAlternativeEn,
    sleepEn,
    hrvEn,
    restingHeartRateEn,
    recoveryTimeEn,
    restDaysEn,
    sorenessEn,
    setsPerMuscleEn,
    restBetweenSetsEn,
    progressiveOverloadEn,
  ],
};

/** The French guides, the ones at the site's root. */
export const GUIDES = GUIDES_BY_LOCALE.fr;

/** The URL of the guides page in each language, and that of a guide. */
export const GUIDES_PATHS: Record<Locale, string> = { fr: "/guides", en: "/en/guides" };
export const GUIDES_PATH = GUIDES_PATHS.fr;
export const guidePath = (slug: string, locale: Locale = "fr") => `${GUIDES_PATHS[locale]}/${slug}`;

export function guideBySlug(slug: string, locale: Locale = "fr"): Guide | undefined {
  return GUIDES_BY_LOCALE[locale].find((guide) => guide.slug === slug);
}

export function guideByKey(key: GuideKey, locale: Locale): Guide | undefined {
  return GUIDES_BY_LOCALE[locale].find((guide) => guide.key === key);
}

/** The same guide in the other language. */
export function translationOf(guide: Guide): Guide | undefined {
  return guideByKey(guide.key, guide.locale === "fr" ? "en" : "fr");
}

/** « 11 décembre 2026 » or « 11 December 2026 » for a YYYY-MM-DD date, whatever the server's time zone. */
export function formatGuideDate(day: string, locale: Locale = "fr"): string {
  const [year, month, date] = day.split("-").map(Number);
  return new Intl.DateTimeFormat(locale === "fr" ? "fr-FR" : "en-GB", {
    day: "numeric",
    month: "long",
    year: "numeric",
    timeZone: "UTC",
  }).format(new Date(Date.UTC(year, month - 1, date)));
}

/** The date in French, for the French guides. */
export const frenchDate = (day: string) => formatGuideDate(day, "fr");
