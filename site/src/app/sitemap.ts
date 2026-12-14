import type { MetadataRoute } from "next";
import { GUIDES_BY_LOCALE, GUIDES_PATHS, guidePath } from "@/guides";
import { SITE_URL } from "@/lib/config";
import { guideLanguages } from "@/lib/guide-seo";
import { HOME_LANGUAGES, HOME_PATH, LEGAL_LANGUAGES, LEGAL_PATH, LOCALES } from "@/lib/i18n";

/**
 * Les `hreflang` des deux accueils, des deux mentions légales et des guides, en adresses complètes (sans `x-default`,
 * que le format du plan ne porte pas).
 */
const languages = { fr: `${SITE_URL}${HOME_LANGUAGES.fr}`, en: `${SITE_URL}${HOME_LANGUAGES.en}` };
const legalLanguages = { fr: `${SITE_URL}${LEGAL_LANGUAGES.fr}`, en: `${SITE_URL}${LEGAL_LANGUAGES.en}` };

/** Des chemins du site en adresses complètes. */
const absolute = (paths: Record<string, string>) =>
  Object.fromEntries(Object.entries(paths).map(([language, path]) => [language, `${SITE_URL}${path}`]));
const guidesLanguages = absolute({ fr: GUIDES_PATHS.fr, en: GUIDES_PATHS.en });

export default function sitemap(): MetadataRoute.Sitemap {
  return [
    { url: `${SITE_URL}${HOME_PATH.fr}`, changeFrequency: "monthly", priority: 1, alternates: { languages } },
    { url: `${SITE_URL}${HOME_PATH.en}`, changeFrequency: "monthly", priority: 0.9, alternates: { languages } },
    { url: `${SITE_URL}${LEGAL_PATH.fr}`, changeFrequency: "yearly", priority: 0.3, alternates: { languages: legalLanguages } },
    { url: `${SITE_URL}${LEGAL_PATH.en}`, changeFrequency: "yearly", priority: 0.3, alternates: { languages: legalLanguages } },
    { url: `${SITE_URL}${GUIDES_PATHS.fr}`, changeFrequency: "monthly", priority: 0.7, alternates: { languages: guidesLanguages } },
    { url: `${SITE_URL}${GUIDES_PATHS.en}`, changeFrequency: "monthly", priority: 0.6, alternates: { languages: guidesLanguages } },
    ...LOCALES.flatMap((locale) =>
      GUIDES_BY_LOCALE[locale].map((guide) => {
        const pair = guideLanguages(guide);
        return {
          url: `${SITE_URL}${guidePath(guide.slug, locale)}`,
          lastModified: guide.updated,
          changeFrequency: "monthly" as const,
          priority: locale === "fr" ? 0.6 : 0.5,
          ...(pair ? { alternates: { languages: absolute({ fr: pair.fr, en: pair.en }) } } : {}),
        };
      }),
    ),
  ];
}
