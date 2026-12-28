/** The site's two languages, the app's own since 1.0.6. French is at the root, English under /en. */
export type Locale = "fr" | "en";

export const LOCALES: readonly Locale[] = ["fr", "en"];

/** The home page's URL in each language. */
export const HOME_PATH: Record<Locale, string> = { fr: "/", en: "/en" };

/**
 * The home page's `hreflang` entries: each version cites the other and itself, and `x-default` points to the
 * French version, the one at the root.
 */
export const HOME_LANGUAGES: Record<Locale | "x-default", string> = {
  fr: HOME_PATH.fr,
  en: HOME_PATH.en,
  "x-default": HOME_PATH.fr,
};

/** The Open Graph locale of each version. */
export const OG_LOCALE: Record<Locale, string> = { fr: "fr_FR", en: "en_GB" };

/** The legal notice's URL in each language. */
export const LEGAL_PATH: Record<Locale, string> = { fr: "/mentions-legales", en: "/en/legal" };

/** The legal notice's `hreflang` entries: each version cites the other and itself, `x-default` points to French. */
export const LEGAL_LANGUAGES: Record<Locale | "x-default", string> = {
  fr: LEGAL_PATH.fr,
  en: LEGAL_PATH.en,
  "x-default": LEGAL_PATH.fr,
};

/**
 * The page of a program shared by link, in each language: the program itself follows `#` in the address. These two
 * addresses also open the app, once it is installed (app/.well-known/apple-app-site-association/route.ts).
 */
export const SHARED_PROGRAM_PATH: Record<Locale, string> = { fr: "/p", en: "/en/p" };
