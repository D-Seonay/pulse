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
 * A guide's structured data: the article, its breadcrumb and the questions the page displays. Only what is
 * visible on the page: same title, same dates, same questions and answers, in the guide's language.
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
        // The guide's Open Graph card has a hashed URL that Next computes at build time: the icon has a stable URL.
        image: `${siteUrl}/icon/light-1024.png`,
        author: { "@id": publisher["@id"] },
        publisher: { "@id": publisher["@id"] },
        isPartOf: { "@id": `${siteUrl}/#website` },
        about: { "@id": `${siteUrl}/#app` },
        citation: guide.sources.map((source) => source.label),
        ...(translation
          ? {
              // The French version is the original, the English one its translation.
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

/** The structured data of a guides page: the list of guides, in the page's order, and its breadcrumb. */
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

/** The title (50 characters at most, « | Pulse » is added) and the description (160 at most) of the guides page. */
export const GUIDES_INDEX_META = { title: GUIDE_COPY.fr.index.metaTitle, description: GUIDE_COPY.fr.index.description };

/** The `hreflang` entries of both guides pages. */
const INDEX_LANGUAGES = { fr: GUIDES_PATHS.fr, en: GUIDES_PATHS.en, "x-default": GUIDES_PATHS.fr };

/** The metadata of a guides page. */
export function guidesIndexMetadata(locale: Locale): Metadata {
  const { metaTitle, description } = GUIDE_COPY[locale].index;
  return {
    title: metaTitle,
    description,
    alternates: { canonical: GUIDES_PATHS[locale], languages: INDEX_LANGUAGES },
    openGraph: { type: "website", locale: OG_LOCALE[locale], url: GUIDES_PATHS[locale], title: metaTitle, description },
  };
}

/** A guide's `hreflang` entries: itself and its translation, `x-default` on the French version. */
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

/** A guide's metadata. */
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
