import type { MetadataRoute } from "next";
import { GUIDES, GUIDES_PATH, guidePath } from "@/guides";
import { SITE_URL } from "@/lib/config";
import { HOME_LANGUAGES, HOME_PATH, LEGAL_LANGUAGES, LEGAL_PATH } from "@/lib/i18n";

/**
 * Les `hreflang` des deux accueils et des deux mentions légales, en adresses complètes (sans `x-default`, que le format
 * du plan ne porte pas).
 */
const languages = { fr: `${SITE_URL}${HOME_LANGUAGES.fr}`, en: `${SITE_URL}${HOME_LANGUAGES.en}` };
const legalLanguages = { fr: `${SITE_URL}${LEGAL_LANGUAGES.fr}`, en: `${SITE_URL}${LEGAL_LANGUAGES.en}` };

export default function sitemap(): MetadataRoute.Sitemap {
  return [
    { url: `${SITE_URL}${HOME_PATH.fr}`, changeFrequency: "monthly", priority: 1, alternates: { languages } },
    { url: `${SITE_URL}${HOME_PATH.en}`, changeFrequency: "monthly", priority: 0.9, alternates: { languages } },
    { url: `${SITE_URL}${LEGAL_PATH.fr}`, changeFrequency: "yearly", priority: 0.3, alternates: { languages: legalLanguages } },
    { url: `${SITE_URL}${LEGAL_PATH.en}`, changeFrequency: "yearly", priority: 0.3, alternates: { languages: legalLanguages } },
    // Les guides n'existent qu'en français : pas de hreflang.
    { url: `${SITE_URL}${GUIDES_PATH}`, changeFrequency: "monthly", priority: 0.7 },
    ...GUIDES.map((guide) => ({
      url: `${SITE_URL}${guidePath(guide.slug)}`,
      lastModified: guide.updated,
      changeFrequency: "monthly" as const,
      priority: 0.6,
    })),
  ];
}
