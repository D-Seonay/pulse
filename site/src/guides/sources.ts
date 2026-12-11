import type { GuideSource } from "./types";

/**
 * Une étude citée par un guide, liée par une recherche PubMed sur son titre : PubMed ouvre directement la notice quand le titre
 * correspond à une seule étude, sans dépendre d'un identifiant recopié à la main.
 */
export function study(reference: string, title: string): GuideSource {
  return {
    label: `${reference} ${title}`,
    url: `https://pubmed.ncbi.nlm.nih.gov/?term=${encodeURIComponent(title)}`,
  };
}
