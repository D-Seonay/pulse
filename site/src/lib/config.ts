import type { Locale } from "./i18n";

export const APP_STORE_ID = "6829265826";
export const APP_STORE_URL = `https://apps.apple.com/fr/app/pulse-r%C3%A9cup%C3%A9ration-muscu/id${APP_STORE_ID}`;

// Lien de campagne d'App Store Connect (Analytics › Acquisition › Campaigns) : les téléchargements venus du site y sont
// comptés sous « site ». Seuls les badges l'utilisent ; les données structurées gardent l'adresse canonique de la fiche.
// Les paramètres vont sur l'adresse de la fiche française : la forme générée par Apple (/app/apple-store/id…, sans pays)
// répond 404 dans un navigateur d'ordinateur, alors que celle-ci ouvre la fiche partout et garde pt et ct.
export const APP_STORE_PROVIDER_TOKEN = "129703446";
const CAMPAIGN_PARAMETERS = `pt=${APP_STORE_PROVIDER_TOKEN}&ct=site&mt=8`;
export const APP_STORE_CAMPAIGN_URL = `${APP_STORE_URL}?${CAMPAIGN_PARAMETERS}`;

// La fiche vue depuis la page anglaise : la même fiche, affichée en anglais (`l=en-GB`, la localisation English (U.K.)
// de docs/app-store/fiche.md §5 ter). L'adresse sans pays (https://apps.apple.com/app/id…) serait plus juste pour un
// visiteur hors de France, mais elle répond 404 dans un navigateur d'ordinateur tant que l'app n'est pas dans le store
// américain (issue #193, vérifié le 6 décembre 2026) : à reprendre une fois #193 réglée.
export const APP_STORE_URL_EN = `${APP_STORE_URL}?l=en-GB`;
export const APP_STORE_CAMPAIGN_URL_EN = `${APP_STORE_URL_EN}&${CAMPAIGN_PARAMETERS}`;

/** L'adresse canonique de la fiche, pour les données structurées. */
export const APP_STORE_URLS: Record<Locale, string> = { fr: APP_STORE_URL, en: APP_STORE_URL_EN };
/** L'adresse des badges, avec les paramètres de campagne. */
export const APP_STORE_CAMPAIGN_URLS: Record<Locale, string> = {
  fr: APP_STORE_CAMPAIGN_URL,
  en: APP_STORE_CAMPAIGN_URL_EN,
};

// Apple a approuvé l'app le 2026-11-24 : le badge est un vrai lien vers la fiche.
export const APP_STORE_LIVE = true;

// À renseigner avant la mise en production : le build Vercel de production échoue tant que c'est null.
export const CONTACT_EMAIL: string | null = "contact@seonay.com";

// Les pages publiques (docs/) sont servies par GitHub Pages, sous le nom du dépôt : le renommer casse ces adresses.
export const PAGES_BASE_URL = "https://d-seonay.github.io/pulse";
export const PRIVACY_URL = `${PAGES_BASE_URL}/confidentialite/`;
export const SUPPORT_URL = `${PAGES_BASE_URL}/support/`;
export const PRIVACY_URL_EN = `${PRIVACY_URL}en/`;
export const SUPPORT_URL_EN = `${SUPPORT_URL}en/`;

// Les adresses du site pour ces pages, dans chaque langue : ce sont elles que le site affiche (pied de page, sections).
export const PRIVACY_PATH: Record<Locale, string> = { fr: "/confidentialite", en: "/en/privacy" };
export const SUPPORT_PATH: Record<Locale, string> = { fr: "/support", en: "/en/support" };

// Les adresses stables, inscrites dans l'app et dans la fiche App Store : le site y redirige vers les pages ci-dessus
// (next.config.ts). Si le dépôt change encore de nom, seule PAGES_BASE_URL est à corriger.
export const PUBLIC_PAGE_REDIRECTS = [
  { source: PRIVACY_PATH.fr, destination: PRIVACY_URL },
  { source: SUPPORT_PATH.fr, destination: SUPPORT_URL },
  { source: PRIVACY_PATH.en, destination: PRIVACY_URL_EN },
  { source: SUPPORT_PATH.en, destination: SUPPORT_URL_EN },
] as const;
export const STUDIO_URL = "https://seonay.com";

// Cookieless audience measurement with self-hosted Umami, loaded on the production site only.
export const UMAMI_WEBSITE_ID = "f6abcfa3-3325-490e-9a13-e771513eb69f";
export const UMAMI_SCRIPT_ORIGIN = "https://stats.seonay.eu";
/** The tracker is served under a custom name (TRACKER_SCRIPT_NAME) so ad blockers do not drop it. */
export const UMAMI_SCRIPT_URL = `${UMAMI_SCRIPT_ORIGIN}/insight.js`;
/** Where the Umami script posts page views: the same self-hosted instance (/api/send). */
export const UMAMI_COLLECT_ORIGIN = "https://stats.seonay.eu";

/**
 * The attributes of the Umami script tag: the website, the only host it counts, and two opt-in reports sent to the
 * same instance, the page speed (Core Web Vitals) and uncaught JavaScript errors. The legal notice mentions both.
 */
export function umamiScriptAttributes(siteUrl: string): Record<string, string> {
  return {
    "data-website-id": UMAMI_WEBSITE_ID,
    "data-domains": new URL(siteUrl).hostname,
    "data-performance": "true",
    "data-errors": "true",
  };
}

type Env = Record<string, string | undefined>;

/** Previews, local builds and e2e runs load no analytics: only Vercel production counts visits. */
export function analyticsEnabled(env: Env): boolean {
  return env.VERCEL_ENV === "production";
}

export function resolveSiteUrl(env: Env): string {
  if (env.NEXT_PUBLIC_SITE_URL) {
    return env.NEXT_PUBLIC_SITE_URL.replace(/\/+$/, "");
  }
  if (env.VERCEL_PROJECT_PRODUCTION_URL) {
    return `https://${env.VERCEL_PROJECT_PRODUCTION_URL}`;
  }
  return "http://localhost:3000";
}

export function assertPublishable(env: Env, contactEmail: string | null): void {
  if (env.VERCEL_ENV === "production" && !contactEmail) {
    throw new Error(
      "CONTACT_EMAIL est vide dans src/lib/config.ts : renseigne-le avant de publier en production.",
    );
  }
}

export const SITE_URL = resolveSiteUrl(process.env);
