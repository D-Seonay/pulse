import type { Locale } from "./i18n";

export const APP_STORE_ID = "6829265826";
export const APP_STORE_URL = `https://apps.apple.com/fr/app/pulse-r%C3%A9cup%C3%A9ration-muscu/id${APP_STORE_ID}`;

// App Store Connect campaign link (Analytics › Acquisition › Campaigns): downloads coming from the site are counted
// there under « site ». Only the badges use it; the structured data keeps the listing's canonical URL.
// The parameters go on the French listing's URL: the form Apple generates (/app/apple-store/id…, without a country)
// answers 404 in a desktop browser, whereas this one opens the listing everywhere and keeps pt and ct.
export const APP_STORE_PROVIDER_TOKEN = "129703446";
const CAMPAIGN_PARAMETERS = `pt=${APP_STORE_PROVIDER_TOKEN}&ct=site&mt=8`;
export const APP_STORE_CAMPAIGN_URL = `${APP_STORE_URL}?${CAMPAIGN_PARAMETERS}`;

// The listing as seen from the English page: the same listing, displayed in English (`l=en-GB`, the English (U.K.)
// localization of docs/app-store/fiche.md §5 ter). The URL without a country (https://apps.apple.com/app/id…) would
// be more accurate for a visitor outside France, but it answers 404 in a desktop browser as long as the app is not in
// the US store (issue #193, checked on December 6, 2026): to revisit once #193 is settled.
export const APP_STORE_URL_EN = `${APP_STORE_URL}?l=en-GB`;
export const APP_STORE_CAMPAIGN_URL_EN = `${APP_STORE_URL_EN}&${CAMPAIGN_PARAMETERS}`;

/** The listing's canonical URL, for the structured data. */
export const APP_STORE_URLS: Record<Locale, string> = { fr: APP_STORE_URL, en: APP_STORE_URL_EN };
/** The badges' URL, with the campaign parameters. */
export const APP_STORE_CAMPAIGN_URLS: Record<Locale, string> = {
  fr: APP_STORE_CAMPAIGN_URL,
  en: APP_STORE_CAMPAIGN_URL_EN,
};

// Apple approved the app on 2026-11-24: the badge is a real link to the listing.
export const APP_STORE_LIVE = true;

// To fill in before going to production: the Vercel production build fails as long as this is null.
export const CONTACT_EMAIL: string | null = "contact@seonay.com";

// The public pages (docs/) are served by GitHub Pages, under the repository's name: renaming it breaks these URLs.
export const PAGES_BASE_URL = "https://d-seonay.github.io/pulse";
export const PRIVACY_URL = `${PAGES_BASE_URL}/confidentialite/`;
export const SUPPORT_URL = `${PAGES_BASE_URL}/support/`;
export const PRIVACY_URL_EN = `${PRIVACY_URL}en/`;
export const SUPPORT_URL_EN = `${SUPPORT_URL}en/`;

// The site's URLs for these pages, in each language: these are the ones the site displays (footer, sections).
export const PRIVACY_PATH: Record<Locale, string> = { fr: "/confidentialite", en: "/en/privacy" };
export const SUPPORT_PATH: Record<Locale, string> = { fr: "/support", en: "/en/support" };

// The stable URLs, written into the app and the App Store listing: the site redirects them to the pages above
// (next.config.ts). If the repository is renamed again, only PAGES_BASE_URL needs fixing.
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
      "CONTACT_EMAIL is empty in src/lib/config.ts: fill it in before publishing to production.",
    );
  }
}

export const SITE_URL = resolveSiteUrl(process.env);
