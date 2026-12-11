import { frenchDate, GUIDES, GUIDES_PATH, guidePath, type Guide } from "@/guides";
import { STUDIO_URL } from "./config";

export { frenchDate };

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
 * qui est visible sur la page : même titre, mêmes dates, mêmes questions et réponses.
 */
export function guideJsonLd(siteUrl: string, guide: Guide): object {
  const url = `${siteUrl}${guidePath(guide.slug)}`;
  return {
    "@context": "https://schema.org",
    "@graph": [
      publisher,
      {
        "@type": "Article",
        "@id": `${url}#article`,
        headline: guide.title,
        description: guide.description,
        inLanguage: "fr",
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
      },
      breadcrumb(siteUrl, [
        { name: "Accueil", path: "/" },
        { name: "Guides", path: GUIDES_PATH },
        { name: guide.title, path: guidePath(guide.slug) },
      ]),
      {
        "@type": "FAQPage",
        "@id": `${url}#faq`,
        inLanguage: "fr",
        mainEntity: guide.faq.map((entry) => ({
          "@type": "Question",
          name: entry.question,
          acceptedAnswer: { "@type": "Answer", text: entry.answer },
        })),
      },
    ],
  };
}

/** Les données structurées de la page /guides : la liste des guides, dans l'ordre de la page, et son fil d'Ariane. */
export function guidesIndexJsonLd(siteUrl: string): object {
  const url = `${siteUrl}${GUIDES_PATH}`;
  return {
    "@context": "https://schema.org",
    "@graph": [
      {
        "@type": "CollectionPage",
        "@id": url,
        url,
        name: GUIDES_INDEX_META.title,
        description: GUIDES_INDEX_META.description,
        inLanguage: "fr",
        isPartOf: { "@id": `${siteUrl}/#website` },
        mainEntity: {
          "@type": "ItemList",
          itemListElement: GUIDES.map((guide, index) => ({
            "@type": "ListItem",
            position: index + 1,
            url: `${siteUrl}${guidePath(guide.slug)}`,
            name: guide.title,
          })),
        },
      },
      breadcrumb(siteUrl, [
        { name: "Accueil", path: "/" },
        { name: "Guides", path: GUIDES_PATH },
      ]),
    ],
  };
}

/** Le titre (50 caractères au plus, « | Pulse » s'ajoute) et la description (160 au plus) de la page /guides. */
export const GUIDES_INDEX_META = {
  title: "Guides récupération et musculation",
  description:
    "Sommeil, VFC, fréquence cardiaque au repos, courbatures, séries par muscle, surcharge progressive : des guides courts et sourcés pour mieux récupérer.",
};
