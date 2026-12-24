import { OG_CONTENT_TYPE, OG_SIZE, OG_TEXT, ogImage } from "@/lib/og-image";

/* The home page's card, also for the legal notice: the home page's image is not inherited by child pages. */
export const alt = OG_TEXT.fr.alt;
export const size = OG_SIZE;
export const contentType = OG_CONTENT_TYPE;

export default function Image() {
  return ogImage("fr");
}
