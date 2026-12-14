import type { Metadata } from "next";
import { APP_STORE_LIVE, SITE_URL } from "./config";
import { HOME_LANGUAGES, HOME_PATH, OG_LOCALE, type Locale } from "./i18n";
import { appleItunesMeta, PAGE_META } from "./seo";

/**
 * Les métadonnées d'une mise en page racine, dans sa langue. Ni adresse canonique ni `hreflang` ici : une page qui
 * définit ses propres `alternates` remplace ceux de la mise en page, et les autres (mentions légales) en hériteraient
 * à tort. Chaque accueil les pose avec `homeAlternates`.
 */
export function rootMetadata(locale: Locale): Metadata {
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
    other: appleItunesMeta(APP_STORE_LIVE),
  };
}

/** L'adresse canonique d'un accueil et les `hreflang` des deux versions (fr, en, x-default). */
export function homeAlternates(locale: Locale): NonNullable<Metadata["alternates"]> {
  return { canonical: HOME_PATH[locale], languages: HOME_LANGUAGES };
}
