import { faqFor } from "@/components/sections/faq-data";
import { APP_STORE_ID, APP_STORE_URLS, STUDIO_URL } from "./config";
import { HOME_PATH, type Locale } from "./i18n";

/** The App Store name of the app (docs/app-store/fiche.md §5). */
export const APP_NAME = "Pulse — Récupération & Muscu";

/**
 * The page title: what people type into a search engine (score de
 * récupération, musculation, iPhone), under 60 characters so it is not cut.
 */
export const PAGE_TITLE = "Pulse : score de récupération et musculation sur iPhone";

/**
 * The meta description: every claim is true for the published build (free,
 * no subscription and no account, the three readings behind the score, the
 * GPS run of version 1.0.3). Under 160 characters.
 */
export const PAGE_DESCRIPTION =
  "App iPhone gratuite : un score de récupération chaque matin (sommeil, VFC, FC au repos), des séances de muscu ajustées et la course GPS. Sans abonnement.";

/** What the app does, one line each, for the structured data. Each line is on the page too. */
const FEATURE_LIST = [
  "Score de récupération chaque matin, à partir du sommeil, de la variabilité cardiaque (VFC) et de la fréquence cardiaque au repos lus dans Apple Santé",
  "Check-in de trois questions sans montre",
  "Écran Nuit avec les phases de sommeil",
  "Journal du soir et Carnet, pour voir ce qui pèse sur la récupération",
  "Programme et séances de musculation ajustés à la récupération, en kilos ou en livres",
  "Course GPS avec annonces vocales, fractionné guidé et tracé",
  "Photos de séance et photos de corps privées",
  "Suivi des compléments, sans conseil de dose",
  "Widgets et Live Activity",
  "Sans compte ni publicité, et aucun serveur ne reçoit les données de santé",
  "En français et en anglais",
];

/** The same lines for the English page, in the words of the English listing (docs/app-store/fiche.md §5 bis). */
const FEATURE_LIST_EN = [
  "A recovery score every morning, from the sleep, heart rate variability (HRV) and resting heart rate read from Apple Health",
  "A three-question check-in when you have no watch",
  "Night screen with sleep stages",
  "Evening journal and Log, to see what weighs on your recovery",
  "Program and strength workouts adjusted to your recovery, in kilograms or pounds",
  "GPS runs with voice announcements, guided intervals and your route",
  "Private workout photos and body photos",
  "Supplement tracking, with no dose advice",
  "Widgets and Live Activity",
  "No account, no ads, and no server receives health data",
  "In English and French",
];

/**
 * What each version of the home page says about itself: the listing's name in its language (§5, and §5 bis for the
 * published English name), the page's title (under 60 characters) and description (under 160).
 */
export const PAGE_META: Record<
  Locale,
  { appName: string; title: string; description: string; features: string[] }
> = {
  fr: {
    appName: APP_NAME,
    title: PAGE_TITLE,
    description: PAGE_DESCRIPTION,
    features: FEATURE_LIST,
  },
  en: {
    appName: "Pulse - Recovery & Gym Log",
    title: "Pulse: recovery score and strength training on iPhone",
    description:
      "Free iPhone app: a recovery score every morning (sleep, HRV, resting heart rate), strength workouts adjusted to it and GPS runs. No subscription.",
    features: FEATURE_LIST_EN,
  },
};

/**
 * The other names of the site. Both versions describe one site (one `@id`), so they give the same list: « Pulse
 * Recovery » first, the name of the domain and the one people type into a search engine, then the App Store names of
 * the app in each language. « Pulse » alone is too common a word for a search engine to tie it to this site.
 */
export const SITE_ALTERNATE_NAMES = [
  "Pulse Recovery",
  APP_NAME,
  "Pulse Récupération",
  "Pulse - Recovery & Gym Log",
  "Pulse - Recovery & Strength",
];

/** The app's languages since 1.0.6. */
const APP_LANGUAGES: Locale[] = ["fr", "en"];

/**
 * The structured data of a home page, as one schema.org graph: the
 * publisher, the site and the app, then the FAQ that the page shows. Only
 * what is visible on the page and true: no rating, since the site shows no
 * reviews. The two versions describe the same site and the same app (same
 * `@id`), each in its language; the page and its FAQ are the version's own.
 */
export function homeJsonLd(siteUrl: string, locale: Locale = "fr"): object {
  const publisher = { "@type": "Organization", "@id": `${STUDIO_URL}/#organization`, name: "Seonay Studio", url: STUDIO_URL };
  const meta = PAGE_META[locale];
  const pageUrl = locale === "fr" ? siteUrl : `${siteUrl}${HOME_PATH[locale]}`;
  return {
    "@context": "https://schema.org",
    "@graph": [
      publisher,
      {
        "@type": "WebSite",
        "@id": `${siteUrl}/#website`,
        url: siteUrl,
        name: "Pulse",
        alternateName: SITE_ALTERNATE_NAMES,
        inLanguage: APP_LANGUAGES,
        publisher: { "@id": publisher["@id"] },
      },
      {
        "@type": "MobileApplication",
        "@id": `${siteUrl}/#app`,
        name: meta.appName,
        alternateName: "Pulse",
        description: meta.description,
        url: pageUrl,
        installUrl: APP_STORE_URLS[locale],
        sameAs: [APP_STORE_URLS[locale]],
        identifier: APP_STORE_ID,
        operatingSystem: "iOS 26",
        applicationCategory: "HealthApplication",
        applicationSubCategory: "Fitness",
        inLanguage: APP_LANGUAGES,
        isAccessibleForFree: true,
        offers: { "@type": "Offer", price: "0", priceCurrency: "EUR" },
        featureList: meta.features,
        image: `${siteUrl}/icon/light-1024.png`,
        screenshot: ["today", "workout", "planning", "stats", "profile"].map((name) => `${siteUrl}/screens/${name}.jpg`),
        publisher: { "@id": publisher["@id"] },
      },
      {
        "@type": "FAQPage",
        "@id": `${pageUrl}/#faq`,
        inLanguage: locale,
        mainEntity: faqFor(locale).map((entry) => ({
          "@type": "Question",
          name: entry.question,
          acceptedAnswer: { "@type": "Answer", text: entry.answer },
        })),
      },
    ],
  };
}

/** Safari's Smart App Banner: only once the app is available. */
export function appleItunesMeta(live: boolean): Record<string, string> {
  return live ? { "apple-itunes-app": `app-id=${APP_STORE_ID}` } : {};
}

/** JSON serialized for a <script type="application/ld+json">: `<` is escaped so it never closes the tag. */
export function jsonLdScript(data: object): string {
  return JSON.stringify(data).replace(/</g, "\\u003c");
}
