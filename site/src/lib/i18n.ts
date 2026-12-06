/** Les deux langues du site, celles de l'app depuis la 1.0.6. Le français est à la racine, l'anglais sous /en. */
export type Locale = "fr" | "en";

export const LOCALES: readonly Locale[] = ["fr", "en"];

/** L'adresse de l'accueil dans chaque langue. */
export const HOME_PATH: Record<Locale, string> = { fr: "/", en: "/en" };

/**
 * Les `hreflang` de l'accueil : chaque version cite l'autre et elle-même, et `x-default` renvoie à la version
 * française, celle de la racine.
 */
export const HOME_LANGUAGES: Record<Locale | "x-default", string> = {
  fr: HOME_PATH.fr,
  en: HOME_PATH.en,
  "x-default": HOME_PATH.fr,
};

/** La langue Open Graph de chaque version. */
export const OG_LOCALE: Record<Locale, string> = { fr: "fr_FR", en: "en_GB" };
