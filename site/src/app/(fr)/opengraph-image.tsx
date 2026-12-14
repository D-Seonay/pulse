import { OG_CONTENT_TYPE, OG_SIZE, OG_TEXT, ogImage } from "@/lib/og-image";

export const alt = OG_TEXT.fr.alt;
export const size = OG_SIZE;
export const contentType = OG_CONTENT_TYPE;

export default function Image() {
  return ogImage("fr");
}
