import type { Metadata } from "next";
import { GUIDES_BY_LOCALE, GUIDES_PATHS, guidePath, translationOf, type Guide } from "@/guides";
import { GUIDE_COPY } from "@/guides/copy";
import { STUDIO_URL } from "./config";
import { HOME_PATH, OG_LOCALE, type Locale } from "./i18n";

const publisher = { "@type": "Organization", "@id": `${STUDIO_URL}/#organization`, name: "Seonay Studio", url: STUDIO_URL };

function breadcrumb(siteUrl: string, trail: { name: string; path: string }[]) {
  return {
    "@type": "BreadcrumbList",
    itemListElement: trail.map((step, index) => ({
      "@type": "ListItem",
      position: index + 1,
      name: step.name,
      item: `${siteUrl}${step.path === "/" ? "" : step.path}`,
    })),
  };
}

/**
 * Les données structurées d'un guide : l'article, son fil d'Ariane et les questions que la page affiche. Rien que ce
 * qui est visible sur la page : même titre, mêmes dates, mêmes questions et réponses, dans la langue du guide.
 */
export function guideJsonLd(siteUrl: string, guide: Guide): object {
  const { locale } = guide;
  const copy = GUIDE_COPY[locale];
  const url = `${siteUrl}${guidePath(guide.slug, locale)}`;
  const translation = translationOf(guide);
  return {
    "@context": "https://schema.org",
    "@graph": [
      publisher,
      {
        "@type": "Article",
        "@id": `${url}#article`,
        headline: guide.title,
        description: guide.description,
        inLanguage: locale,
        datePublished: guide.published,
        dateModified: guide.updated,
        mainEntityOfPage: url,
        url,
        // La carte Open Graph du guide a une adresse à empreinte que Next calcule au build : l'icône a une adresse stable.
        image: `${siteUrl}/icon/light-1024.png`,
        author: { "@id": publisher["@id"] },
        publisher: { "@id": publisher["@id"] },
        isPartOf: { "@id": `${siteUrl}/#website` },
        about: { "@id": `${siteUrl}/#app` },
        citation: guide.sources.map((source) => source.label),
        ...(translation
          ? {
              // La version française est l'originale, l'anglaise sa traduction.
              [locale === "fr" ? "workTranslation" : "translationOfWork"]: {
                "@id": `${siteUrl}${guidePath(translation.slug, translation.locale)}#article`,
              },
            }
          : {}),
      },
      breadcrumb(siteUrl, [
        { name: copy.home, path: HOME_PATH[locale] },
        { name: copy.guides, path: GUIDES_PATHS[locale] },
        { name: guide.title, path: guidePath(guide.slug, locale) },
      ]),
      {
        "@type": "FAQPage",
        "@id": `${url}#faq`,
        inLanguage: locale,
        mainEntity: guide.faq.map((entry) => ({
          "@type": "Question",
          name: entry.question,
          acceptedAnswer: { "@type": "Answer", text: entry.answer },
        })),
      },
    ],
  };
}

/** Les données structurées d'une page des guides : la liste des guides, dans l'ordre de la page, et son fil d'Ariane. */
export function guidesIndexJsonLd(siteUrl: string, locale: Locale = "fr"): object {
  const copy = GUIDE_COPY[locale];
  const url = `${siteUrl}${GUIDES_PATHS[locale]}`;
  return {
    "@context": "https://schema.org",
    "@graph": [
      {
        "@type": "CollectionPage",
        "@id": url,
        url,
        name: copy.index.metaTitle,
        description: copy.index.description,
        inLanguage: locale,
        isPartOf: { "@id": `${siteUrl}/#website` },
        mainEntity: {
          "@type": "ItemList",
          itemListElement: GUIDES_BY_LOCALE[locale].map((guide, index) => ({
            "@type": "ListItem",
            position: index + 1,
            url: `${siteUrl}${guidePath(guide.slug, locale)}`,
            name: guide.title,
          })),
        },
      },
      breadcrumb(siteUrl, [
        { name: copy.home, path: HOME_PATH[locale] },
        { name: copy.guides, path: GUIDES_PATHS[locale] },
      ]),
    ],
  };
}

/** Le titre (50 caractères au plus, « | Pulse » s'ajoute) et la description (160 au plus) de la page des guides. */
export const GUIDES_INDEX_META = { title: GUIDE_COPY.fr.index.metaTitle, description: GUIDE_COPY.fr.index.description };

/** Les `hreflang` des deux pages des guides. */
const INDEX_LANGUAGES = { fr: GUIDES_PATHS.fr, en: GUIDES_PATHS.en, "x-default": GUIDES_PATHS.fr };

/** Les métadonnées d'une page des guides. */
export function guidesIndexMetadata(locale: Locale): Metadata {
  const { metaTitle, description } = GUIDE_COPY[locale].index;
  return {
    title: metaTitle,
    description,
    alternates: { canonical: GUIDES_PATHS[locale], languages: INDEX_LANGUAGES },
    openGraph: { type: "website", locale: OG_LOCALE[locale], url: GUIDES_PATHS[locale], title: metaTitle, description },
  };
}

/** Les `hreflang` d'un guide : lui et sa traduction, `x-default` sur la version française. */
export function guideLanguages(guide: Guide): Record<string, string> | undefined {
  const translation = translationOf(guide);
  if (!translation) return undefined;
  const fr = guide.locale === "fr" ? guide : translation;
  const en = guide.locale === "en" ? guide : translation;
  return {
    fr: guidePath(fr.slug, "fr"),
    en: guidePath(en.slug, "en"),
    "x-default": guidePath(fr.slug, "fr"),
  };
}

/** Les métadonnées d'un guide. */
export function guideMetadata(guide: Guide): Metadata {
  const path = guidePath(guide.slug, guide.locale);
  return {
    title: guide.metaTitle,
    description: guide.description,
    alternates: { canonical: path, languages: guideLanguages(guide) },
    openGraph: {
      type: "article",
      locale: OG_LOCALE[guide.locale],
      url: path,
      title: guide.metaTitle,
      description: guide.description,
      publishedTime: guide.published,
      modifiedTime: guide.updated,
    },
    twitter: { card: "summary_large_image", title: guide.metaTitle, description: guide.description },
  };
}
