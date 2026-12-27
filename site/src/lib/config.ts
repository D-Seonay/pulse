import type { Locale } from "./i18n";

export const APP_STORE_ID = "6829265826";
export const APP_STORE_URL = `https://apps.apple.com/fr/app/pulse-r%C3%A9cup%C3%A9ration-muscu/id${APP_STORE_ID}`;

// App Store Connect campaign link (Analytics › Acquisition › Campaigns): downloads coming from the site are counted
// there under « site ». Only the badges use it; the structured data keeps the listing's canonical URL.
export const APP_STORE_PROVIDER_TOKEN = "129703446";
/**
 * The campaigns App Store Connect counts apart: « site » for the badges of the site, « shared-program » for those
 * of the page a shared program link leads to (/p, /en/p), so the downloads a shared link brings can be told apart.
 */
export type AppStoreCampaign = "site" | "shared-program";
const campaignParameters = (campaign: AppStoreCampaign) => `pt=${APP_STORE_PROVIDER_TOKEN}&ct=${campaign}&mt=8`;
export const APP_STORE_CAMPAIGN_URL = `${APP_STORE_URL}?${campaignParameters("site")}`;

// The English page names no country: the App Store opens the visitor's own store on an iPhone, and the US listing in a
// desktop browser. The app is in the US, UK, Irish, Australian and Canadian stores (issue #193, checked on
// December 23, 2026).
export const APP_STORE_URL_EN = `https://apps.apple.com/app/id${APP_STORE_ID}`;
export const APP_STORE_CAMPAIGN_URL_EN = `${APP_STORE_URL_EN}?${campaignParameters("site")}`;

/** The listing's canonical URL, for the structured data. */
export const APP_STORE_URLS: Record<Locale, string> = { fr: APP_STORE_URL, en: APP_STORE_URL_EN };
/** The badges' URL, with the campaign parameters. */
export const APP_STORE_CAMPAIGN_URLS: Record<Locale, string> = {
  fr: APP_STORE_CAMPAIGN_URL,
  en: APP_STORE_CAMPAIGN_URL_EN,
};
/** A badge's URL for a campaign: the listing of the language, with the parameters of that campaign. */
export function appStoreCampaignUrl(locale: Locale, campaign: AppStoreCampaign = "site"): string {
  return `${APP_STORE_URLS[locale]}?${campaignParameters(campaign)}`;
}

// Apple approved the app on 2026-11-24: the badge is a real link to the listing.
export const APP_STORE_LIVE = true;

/**
 * The app as iOS names it in the associated domain file (/.well-known/apple-app-site-association): the developer
 * team, then the bundle identifier, both from Pulse.xcodeproj.
 */
export const APPLE_APP_ID = "UP9NVJDBKA.fr.seonay.pulse";
/** The address scheme the app registers (Pulse/Info.plist): an address that starts with it opens Pulse. */
export const APP_URL_SCHEME = "fr.seonay.pulse";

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
 *
 * `data-exclude-hash` keeps what follows `#` out of every address the script sends: a shared program is written
 * there (/p, /en/p) and must never reach the server. An error report carries the message and the stack of the
 * error, which can quote what a page was reading: the pages of a shared program load the script with
 * `errorReports: false`, so the script does not listen for errors at all there.
 */
export function umamiScriptAttributes(
  siteUrl: string,
  { errorReports = true }: { errorReports?: boolean } = {},
): Record<string, string> {
  return {
    "data-website-id": UMAMI_WEBSITE_ID,
    "data-domains": new URL(siteUrl).hostname,
    "data-exclude-hash": "true",
    "data-performance": "true",
    ...(errorReports ? { "data-errors": "true" } : {}),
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
