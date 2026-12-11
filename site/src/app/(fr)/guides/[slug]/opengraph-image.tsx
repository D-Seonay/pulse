import { GUIDES_BY_LOCALE, guideBySlug } from "@/guides";
import { OG_CONTENT_TYPE, OG_SIZE, ogCard } from "@/lib/og-image";

export const size = OG_SIZE;
export const contentType = OG_CONTENT_TYPE;
export const alt = "Un guide Pulse sur la récupération et la musculation";

export function generateStaticParams() {
  return GUIDES_BY_LOCALE.fr.map((guide) => ({ slug: guide.slug }));
}

/** La carte d'un guide : la même trame que l'accueil, avec les deux lignes de titre du guide. */
export default async function Image({ params }: { params: Promise<{ slug: string }> }) {
  const guide = guideBySlug((await params).slug, "fr");
  return ogCard({
    title: guide?.ogTitle ?? ["Guides", "Pulse"],
    caption: "Guide Pulse · récupération et musculation",
    titleSize: 96,
  });
}
