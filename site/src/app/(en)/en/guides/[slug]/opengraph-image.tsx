import { GUIDES_BY_LOCALE, guideBySlug } from "@/guides";
import { OG_CONTENT_TYPE, OG_SIZE, ogCard } from "@/lib/og-image";

export const size = OG_SIZE;
export const contentType = OG_CONTENT_TYPE;
export const alt = "A Pulse guide on recovery and strength training";

export function generateStaticParams() {
  return GUIDES_BY_LOCALE.en.map((guide) => ({ slug: guide.slug }));
}

/** The card of an English guide: the home page's halftone, with the guide's two title lines. */
export default async function Image({ params }: { params: Promise<{ slug: string }> }) {
  const guide = guideBySlug((await params).slug, "en");
  return ogCard({
    title: guide?.ogTitle ?? ["Guides", "Pulse"],
    caption: "Pulse guide · recovery and strength training",
    titleSize: 96,
  });
}
