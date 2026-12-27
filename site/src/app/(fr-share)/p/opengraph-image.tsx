import { OG_CONTENT_TYPE, OG_SIZE, ogCard } from "@/lib/og-image";
import { SHARED_PROGRAM_META } from "@/lib/shared-program/metadata";

/* The share image of every shared program link: the server never sees the program, so the card cannot show it. */
export const alt = SHARED_PROGRAM_META.fr.alt;
export const size = OG_SIZE;
export const contentType = OG_CONTENT_TYPE;

export default function Image() {
  return ogCard({ title: SHARED_PROGRAM_META.fr.card, caption: SHARED_PROGRAM_META.fr.caption, titleSize: 104 });
}
