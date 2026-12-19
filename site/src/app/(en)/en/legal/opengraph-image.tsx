import { OG_CONTENT_TYPE, OG_SIZE, OG_TEXT, ogImage } from "@/lib/og-image";

/* La carte de l'accueil, aussi pour la page légale anglaise : celle de l'accueil ne descend pas aux pages filles. */
export const alt = OG_TEXT.en.alt;
export const size = OG_SIZE;
export const contentType = OG_CONTENT_TYPE;

export default function Image() {
  return ogImage("en");
}
