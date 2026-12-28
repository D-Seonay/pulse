import type { Metadata } from "next";
import { APP_STORE_LIVE, SITE_URL } from "./config";
import { HOME_LANGUAGES, HOME_PATH, OG_LOCALE, type Locale } from "./i18n";
import { appleItunesMeta, PAGE_META } from "./seo";

/**
 * The metadata of a root layout, in its language. No canonical URL and no `hreflang` here: a page that
 * defines its own `alternates` replaces the layout's, and the others (legal notice) would wrongly inherit
 * them. Each home page sets them with `homeAlternates`.
 * `smartAppBanner: false` leaves out Safari's own banner: on the pages of a shared program its « Ouvrir » button
 * would open the app without the program, where the link of the page opens it with it.
 */
export function rootMetadata(locale: Locale, { smartAppBanner = true }: { smartAppBanner?: boolean } = {}): Metadata {
  const { title, description } = PAGE_META[locale];
  const other: Locale = locale === "fr" ? "en" : "fr";
  return {
    metadataBase: new URL(SITE_URL),
    title: { default: title, template: "%s | Pulse" },
    description,
    openGraph: {
      type: "website",
      locale: OG_LOCALE[locale],
      alternateLocale: [OG_LOCALE[other]],
      siteName: "Pulse",
      title,
      description,
    },
    twitter: { card: "summary_large_image", title, description },
    other: appleItunesMeta(APP_STORE_LIVE && smartAppBanner),
  };
}

/** A home page's canonical URL and the `hreflang` entries of both versions (fr, en, x-default). */
export function homeAlternates(locale: Locale): NonNullable<Metadata["alternates"]> {
  return { canonical: HOME_PATH[locale], languages: HOME_LANGUAGES };
}
