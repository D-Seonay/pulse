import type { GuideSource } from "./types";

/**
 * A study cited by a guide, linked through a PubMed search on its title: PubMed opens the record directly when the
 * title matches a single study, without depending on an identifier copied by hand.
 */
export function study(reference: string, title: string): GuideSource {
  return {
    label: `${reference} ${title}`,
    url: `https://pubmed.ncbi.nlm.nih.gov/?term=${encodeURIComponent(title)}`,
  };
}
